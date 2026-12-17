// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/services/audio_service.dart';
import 'package:simple_shot_timer/services/ios_audio_session.dart';
import 'package:simple_shot_timer/services/pcm_source.dart';
import 'package:simple_shot_timer/services/shot_detector.dart';

class _Clock extends Fake implements Stopwatch {
  @override
  int elapsedMilliseconds = 0;
}

class _FakePcmSource implements PcmSource, MicPermission {
  StreamController<PcmChunk>? _chunks;
  StreamController<PcmChunk> get chunks => _chunks!;
  final calls = <String>[];
  var _nextFrame = 0;
  bool permissionGranted = true;
  int rate = 44100;
  int stops = 0;
  Object? startError;
  Object? stopError;

  @override
  Future<bool> hasPermission() async {
    calls.add('permission');
    return permissionGranted;
  }

  @override
  Future<PcmSession> start() async {
    calls.add('start');
    if (startError case final error?) throw error;
    if (_chunks != null && !chunks.isClosed) {
      throw StateError('Capture already active');
    }
    _chunks = StreamController<PcmChunk>.broadcast(sync: true);
    _nextFrame = 0;
    return PcmSession(sampleRateHz: rate, chunks: chunks.stream);
  }

  void emit(Uint8List bytes) {
    chunks.add(PcmChunk(pcm16le: bytes, firstFrameIndex: _nextFrame));
    _nextFrame += bytes.lengthInBytes ~/ 2;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    stops++;
    if (stopError case final error?) throw error;
    await _chunks?.close();
  }

  @override
  Future<void> dispose() async {
    await _chunks?.close();
  }
}

Uint8List _impulse({int peakFrame = 441, int? weakerPeakFrame}) {
  final pcm = ByteData(882 * 2)..setInt16(peakFrame * 2, 32767, Endian.little);
  if (weakerPeakFrame != null) {
    pcm.setInt16(weakerPeakFrame * 2, 28000, Endian.little);
  }
  return pcm.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // At 44.1 kHz, the two peaks leave different tails: 15 ms and 4 ms.
  for (final (peakFrame, expectedMs) in [(200, 385), (700, 396)]) {
    test(
        'live timing subtracts delivery delay and the tail at frame $peakFrame',
        () async {
      final source = _FakePcmSource();
      final detector = ShotDetector(source: source, permission: source);
      addTearDown(detector.dispose);
      final clock = _Clock();
      final shot = detector.events.first;

      await detector.start(clock: clock, threshold: 0.5, echoFilterMs: 80);
      clock.elapsedMilliseconds = 500;
      source.emit(_impulse(peakFrame: peakFrame));
      expect(await shot.timeout(const Duration(seconds: 2)), expectedMs);
    });
  }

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

    group('iOS session and permission', () {
      const channel = MethodChannel('cc.jami.simpleshottimer/audio_session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      setUp(() {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        IosAudioSession.lastError = null;
        messenger.setMockMethodCallHandler(channel, (call) async {
          source.calls.add(call.method);
          return null;
        });
      });

      tearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
        IosAudioSession.lastError = null;
      });

      final starts = <String, Future<void> Function()>{
        'live timing': () => startLive(),
        'mic monitoring': () => detector.startMonitoring(),
        'auto-calibration': () => detector.startCalibration(),
      };

      for (final mode in starts.entries) {
        test('${mode.key} does not open capture or change mode when denied',
            () async {
          source.permissionGranted = false;
          await expectLater(
            mode.value(),
            throwsA(isA<StateError>().having(
              (error) => error.message,
              'message',
              'Microphone permission denied',
            )),
          );
          expect(source.calls, ['permission']);
          expect(detector.isRunning, isFalse);
        });

        test('${mode.key} sets measurement mode before attempting capture',
            () async {
          await mode.value();
          expect(source.calls, ['permission', 'useMeasurementMode', 'start']);
        });
      }

      test('failed capture start restores default mode and rethrows', () async {
        final failure = StateError('start failed');
        source.startError = failure;
        await expectLater(startLive(), throwsA(same(failure)));
        expect(source.calls,
            ['permission', 'useMeasurementMode', 'start', 'useDefaultMode']);
        expect(detector.isRunning, isFalse);
      });

      test('rejected rate stops capture before restoring default mode',
          () async {
        source.rate = 48000;
        await expectLater(startLive(), throwsStateError);
        expect(source.calls, [
          'permission',
          'useMeasurementMode',
          'start',
          'stop',
          'useDefaultMode',
        ]);
        expect(source.chunks.isClosed, isTrue);
        expect(detector.isRunning, isFalse);
      });
    });

    test('live mode only emits the strongest peak per chunk', () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive(echoFilterMs: 0);
      clock.elapsedMilliseconds = 500;
      source.emit(_impulse(peakFrame: 700, weakerPeakFrame: 200));
      await Future<void>.delayed(Duration.zero);
      expect(shots, [396]);
      await sub.cancel();
    });

    test('live mode filters echoes and initially blanks detections', () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive(blankingMs: 300);
      for (final arrival in [250, 350, 500, 540, 700]) {
        clock.elapsedMilliseconds = arrival;
        source.emit(_impulse());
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
      source.emit(pcm.buffer.asUint8List());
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

    test('rate rejection reports both the wrong rate and a cleanup failure',
        () async {
      source.rate = 48000;
      source.stopError = StateError('recorder stop failed');
      try {
        await expectLater(
          startLive(),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('48000 Hz'), contains('44100 Hz'),
                contains('recorder stop failed')),
          )),
        );
        expect(source.stops, 1);
        expect(source.chunks.hasListener, isFalse);
        expect(detector.isRunning, isFalse);
      } finally {
        source.stopError = null;
      }
    });

    test('live stream error is forwarded without ending detection', () async {
      final failure = StateError('capture failed');
      final events = expectLater(
          detector.events, emitsInOrder([emitsError(same(failure)), 390]));
      await startLive();
      source.chunks.addError(failure);
      clock.elapsedMilliseconds = 500;
      source.emit(_impulse());
      await events;
    });

    test('monitoring tracks peaks, stream errors and completion', () async {
      await detector.startMonitoring();
      source.emit(_impulse());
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
      source.emit(Uint8List(8192));
      source.emit(_impulse());
      await event.timeout(const Duration(seconds: 2));
      source.chunks.addError(StateError('capture failed'));
      expect(detector.lastError, contains('capture failed'));
    });

    test('stop detaches the listener and restart accepts audio again',
        () async {
      final shots = <int>[];
      final sub = detector.events.listen(shots.add);
      await startLive();
      final oldChunks = source.chunks;
      clock.elapsedMilliseconds = 500;
      source.emit(_impulse());
      await detector.stop();
      expect(source.stops, 1);
      expect(oldChunks.isClosed, isTrue);
      expect(oldChunks.hasListener, isFalse);
      expect(
          () => oldChunks
              .add(PcmChunk(pcm16le: _impulse(), firstFrameIndex: 882)),
          throwsStateError);
      await startLive();
      expect(source.chunks, isNot(same(oldChunks)));
      clock.elapsedMilliseconds = 900;
      source.emit(_impulse());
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
