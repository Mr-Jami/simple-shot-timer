// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:typed_data';
import 'package:record/record.dart';
import 'pcm_source.dart';

/// Adapts the existing bytes-only recorder stream without rechunking it.
class RecordPcmSource implements PcmSource, MicPermission {
  RecordPcmSource({AudioRecorder? recorder})
      : _recorder = recorder ?? AudioRecorder();

  static const _config = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 44100,
    numChannels: 1,
    // Keep the existing raw input; voice processing can suppress impulses.
    androidConfig: AndroidRecordConfig(
      audioSource: AndroidAudioSource.unprocessed,
    ),
    // ShotDetector manages the iOS audio-session mode.
    // ignore: deprecated_member_use
    iosConfig: IosRecordConfig(manageAudioSession: false),
  );

  final AudioRecorder _recorder;
  bool _disposed = false;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<PcmSession> start() async {
    if (_disposed) throw StateError('Capture source has been disposed');
    final stream = await _recorder.startStream(_config);
    // `record` returns PCM bytes without capture timestamps or frame numbers.
    // Count frames delivered to Dart; this cannot reveal frames lost before delivery.
    var nextFrame = 0;
    StreamSubscription<Uint8List>? subscription;
    late final StreamController<PcmChunk> chunks;
    chunks = StreamController<PcmChunk>(
      sync: true,
      onListen: () {
        subscription = stream.listen(
          (bytes) {
            final chunk = PcmChunk(pcm16le: bytes, firstFrameIndex: nextFrame);
            nextFrame += bytes.lengthInBytes ~/ 2;
            chunks.add(chunk);
          },
          onError: chunks.addError,
          onDone: () => unawaited(chunks.close()),
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () async {
        await subscription?.cancel();
      },
    );
    return PcmSession(
      sampleRateHz: _config.sampleRate,
      chunks: chunks.stream,
    );
  }

  @override
  Future<void> stop() async {
    if (await _recorder.isRecording()) await _recorder.stop();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _recorder.dispose();
  }
}
