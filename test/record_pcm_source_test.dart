// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:simple_shot_timer/services/record_pcm_source.dart';

class _Recorder extends Fake implements AudioRecorder {
  late StreamController<Uint8List> audio;
  late RecordConfig config;
  bool recording = false;
  int permissionChecks = 0;
  bool disposed = false;

  @override
  Future<bool> hasPermission() async {
    permissionChecks++;
    return true;
  }

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    this.config = config;
    recording = true;
    audio = StreamController<Uint8List>.broadcast(sync: true);
    return audio.stream;
  }

  @override
  Future<bool> isRecording() async => recording;

  @override
  Future<String?> stop() async {
    recording = false;
    await audio.close();
    return null;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  test('each capture session permits only one listener', () async {
    final recorder = _Recorder();
    final source = RecordPcmSource(recorder: recorder);
    final session = await source.start();
    final received = session.chunks.toList();
    expect(() => session.chunks.listen((_) {}), throwsStateError);
    recorder.audio.add(Uint8List(4));
    recorder.audio.add(Uint8List(2));
    await source.stop();
    expect((await received).map((chunk) => chunk.firstFrameIndex), [0, 2]);
    await source.dispose();
  });

  test('forwards the original chunks and resets frame indices on restart',
      () async {
    final recorder = _Recorder();
    final source = RecordPcmSource(recorder: recorder);
    expect(await source.hasPermission(), isTrue);
    expect(recorder.permissionChecks, 1);
    final first = Uint8List.fromList([1, 2, 3, 4]);
    final second = Uint8List.fromList([5, 6]);

    final session = await source.start();
    expect(session.sampleRateHz, 44100);
    expect(recorder.config.sampleRate, session.sampleRateHz);
    expect(recorder.config.encoder, AudioEncoder.pcm16bits);
    expect(recorder.config.numChannels, 1);
    // ignore: deprecated_member_use
    expect(recorder.config.iosConfig.manageAudioSession, isFalse);
    expect(recorder.config.androidConfig.audioSource,
        AndroidAudioSource.unprocessed);
    final received = session.chunks.toList();
    recorder.audio.add(first);
    recorder.audio.add(second);
    await source.stop();
    final chunks = await received;
    expect(chunks.map((chunk) => chunk.firstFrameIndex), [0, 2]);
    expect(chunks[0].pcm16le, same(first));
    expect(chunks[1].pcm16le, same(second));

    final restarted = await source.start();
    final newChunk = restarted.chunks.first;
    recorder.audio.add(second);
    expect((await newChunk).firstFrameIndex, 0);
    await source.stop();
    await source.dispose();
    expect(recorder.disposed, isTrue);
    await expectLater(source.start(), throwsStateError);
  });

  test('preserves errors and completion exposed by the recorder stream',
      () async {
    final recorder = _Recorder();
    final source = RecordPcmSource(recorder: recorder);
    final session = await source.start();
    final error = StateError('recorder stream failed');
    final received = expectLater(
        session.chunks, emitsInOrder([emitsError(same(error)), emitsDone]));
    recorder.audio.addError(error);
    await source.stop();
    await received;
    await source.dispose();
  });
}
