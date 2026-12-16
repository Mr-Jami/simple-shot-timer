// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/services/audio_service.dart';
import 'package:simple_shot_timer/services/pcm_source.dart';
import 'package:simple_shot_timer/services/shot_detector.dart';

class _Clock extends Fake implements Stopwatch {
  @override
  int elapsedMilliseconds = 0;
}

class _FakePcmSource implements PcmSource, MicPermission {
  final chunks = StreamController<PcmChunk>.broadcast(sync: true);
  int rate = 44100;
  int stops = 0;
  Object? startError;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<PcmSession> start() async {
    if (startError case final error?) throw error;
    return PcmSession(sampleRateHz: rate, chunks: chunks.stream);
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() => chunks.close();
}

PcmChunk _impulse({bool secondPeak = false}) {
  final pcm = ByteData(882 * 2)..setInt16(441 * 2, 32767, Endian.little);
  if (secondPeak) pcm.setInt16(600 * 2, 28000, Endian.little);
  return PcmChunk(pcm16le: pcm.buffer.asUint8List(), firstFrameIndex: 0);
}

void main() {
  test('live timing subtracts delivery delay and the tail of the chunk',
      () async {
    final source = _FakePcmSource();
    final detector = ShotDetector(source: source, permission: source);
    final clock = _Clock();
    final shots = <int>[];
    final sub = detector.events.listen(shots.add);

    await detector.start(clock: clock, threshold: 0.5, echoFilterMs: 80);
    // A 20 ms chunk, with its only impulse exactly 10 ms from the end.
    clock.elapsedMilliseconds = 500;
    source.chunks.add(_impulse());
    await Future<void>.delayed(Duration.zero);
    expect(shots, [390]);

    await sub.cancel();
    await detector.dispose();
  });

  group('capture through PcmSource', () {
    late _FakePcmSource source;
    late ShotDetector detector;
    late _Clock clock;

    setUp(() {
      source = _FakePcmSource();
      detector = ShotDetector(source: source, permission: source);
      clock = _Clock();
    });
    tearDown(() => detector.dispose());

    Future<void> startLive({int echoFilterMs = 80, int blankingMs = 0}) =>
        detector.start(
          clock: clock,
          threshold: 0.5,
          echoFilterMs: echoFilterMs,
          blankingMs: blankingMs,
        );

    test('live mode only emits the strongest peak per chunk', () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive(echoFilterMs: 0);
      clock.elapsedMilliseconds = 500;
      source.chunks.add(_impulse(secondPeak: true));
      await Future<void>.delayed(Duration.zero);
      expect(shots, [390]);
      await sub.cancel();
    });

    test('live mode filters echoes and initially blanks detections', () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive(blankingMs: 300);
      for (final arrival in [250, 350, 500, 540, 700]) {
        clock.elapsedMilliseconds = arrival;
        source.chunks.add(_impulse());
      }
      await Future<void>.delayed(Duration.zero);
      expect(shots, [390, 590]);
      await sub.cancel();
    });

    test('beep onset uses the existing timer timeline', () async {
      final onsets = <int>[];
      final sub = detector.beepOnsetEvents.listen(onsets.add);
      await startLive();
      detector.armBeepDetection();
      final pcm = ByteData((2048 + 4000) * 2);
      for (var i = 0; i < 4000; i++) {
        final angle = 2 * math.pi * AudioService.beepFrequencyHz * i / 44100;
        pcm.setInt16(
            (2048 + i) * 2, (math.sin(angle) * 9830).round(), Endian.little);
      }
      clock.elapsedMilliseconds = 500;
      source.chunks
          .add(PcmChunk(pcm16le: pcm.buffer.asUint8List(), firstFrameIndex: 0));
      await Future<void>.delayed(Duration.zero);
      expect(onsets, hasLength(1));
      expect(onsets.single, inInclusiveRange(300, 325));
      await sub.cancel();
    });

    test('unsupported rate releases capture and allows a later start',
        () async {
      source.rate = 48000;
      await expectLater(startLive(), throwsA(isA<StateError>()));
      expect(source.stops, 1);
      expect(detector.isRunning, isFalse);
      source.rate = 44100;
      await startLive();
      expect(detector.isRunning, isTrue);
    });

    test('startup failure is rethrown without attaching a stream', () async {
      final failure = StateError('start failed');
      source.startError = failure;
      await expectLater(startLive(), throwsA(same(failure)));
      expect(detector.isRunning, isFalse);
    });

    test('live stream error is forwarded without ending detection', () async {
      final failure = StateError('capture failed');
      final events = expectLater(
          detector.events, emitsInOrder([emitsError(same(failure)), 390]));
      await startLive();
      source.chunks.addError(failure);
      clock.elapsedMilliseconds = 500;
      source.chunks.add(_impulse());
      await events;
    });

    test('monitoring tracks peaks, stream errors and completion', () async {
      await detector.startMonitoring();
      source.chunks.add(_impulse());
      expect(detector.lastPeak, greaterThan(0.5));
      source.chunks.addError(StateError('capture failed'));
      expect(detector.lastError, contains('capture failed'));
      await source.chunks.close();
      expect(detector.lastError, endsWith('[stream done]'));
    });

    test('calibration emits a calibration event and records stream errors',
        () async {
      final event = detector.calibrationEvents.first;
      await detector.startCalibration();
      // Prime the spectral window with quiet audio before the impulse.
      source.chunks.add(PcmChunk(pcm16le: Uint8List(8192), firstFrameIndex: 0));
      source.chunks.add(_impulse());
      await event.timeout(const Duration(seconds: 2));
      source.chunks.addError(StateError('capture failed'));
      expect(detector.lastError, contains('capture failed'));
    });

    test('stop detaches the listener and restart accepts audio again',
        () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive();
      clock.elapsedMilliseconds = 500;
      source.chunks.add(_impulse());
      await detector.stop();
      clock.elapsedMilliseconds = 700;
      source.chunks.add(_impulse());
      await startLive();
      clock.elapsedMilliseconds = 900;
      source.chunks.add(_impulse());
      await Future<void>.delayed(Duration.zero);
      expect(shots, [390, 790]);
      await sub.cancel();
    });
  });

  group('AppSettings.detectionThreshold', () {
    test('100% sensitivity → threshold 0 (catch everything)', () {
      const s = AppSettings(sensitivityPercent: 100);
      expect(s.detectionThreshold, 0.0);
    });

    test('0% sensitivity → threshold 1 (nothing crosses)', () {
      const s = AppSettings(sensitivityPercent: 0);
      expect(s.detectionThreshold, 1.0);
    });

    test('50% sensitivity → threshold 0.5', () {
      const s = AppSettings(sensitivityPercent: 50);
      expect(s.detectionThreshold, closeTo(0.5, 1e-9));
    });

    test('values outside 0..100 are clamped', () {
      expect(
        const AppSettings(sensitivityPercent: -50).detectionThreshold,
        1.0,
      );
      expect(
        const AppSettings(sensitivityPercent: 250).detectionThreshold,
        0.0,
      );
    });
  });
}
