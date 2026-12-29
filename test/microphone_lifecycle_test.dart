// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/screens/auto_configure_screen.dart';
import 'package:simple_shot_timer/screens/mic_test_screen.dart';
import 'package:simple_shot_timer/services/pcm_source.dart';
import 'package:simple_shot_timer/services/shot_detector.dart';
import 'package:simple_shot_timer/widgets/mic_level_meter.dart';

class _FakePcmSource implements PcmSource, MicPermission {
  final permission = Completer<bool>();
  final stream = StreamController<PcmChunk>.broadcast();
  bool recording = false;
  bool failsToStart = false;
  bool failsToStop = false;
  int asked = 0;
  int starts = 0;
  int stops = 0;
  @override
  Future<bool> hasPermission() {
    asked++;
    return permission.future;
  }

  @override
  Future<PcmSession> start() async {
    if (failsToStart) throw StateError('in use by a call');
    starts++;
    recording = true;
    return PcmSession(chunks: stream.stream, sampleRateHz: 44100);
  }

  @override
  Future<void> stop() async {
    if (!recording) return;
    recording = false;
    stops++;
    if (failsToStop) throw StateError('did not close');
  }

  @override
  Future<void> dispose() async {}
}

class _Strings extends LocalizationsDelegate<AppLocalizations> {
  const _Strings();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale, {});
  @override
  bool shouldReload(_Strings old) => false;
}

/// 4096 samples of silence with a loud click in the middle: what
/// Auto-configure takes for a shot.
PcmChunk _bang() {
  final samples = Int16List(4096);
  for (var i = 0; i < 40; i++) {
    samples[2048 + i] = i.isEven ? 24000 : -24000;
  }
  return PcmChunk(
    pcm16le: samples.buffer.asUint8List(),
    firstFrameIndex: 0,
  );
}

const _hide = [AppLifecycleState.inactive, AppLifecycleState.hidden];
const _show = [
  AppLifecycleState.paused,
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  group('the app goes out of sight', () {
    late _FakePcmSource recorder;

    /// Lets the microphone's queue and the page catch up.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> go(WidgetTester tester, List<AppLifecycleState> states) async {
      states.forEach(tester.binding.handleAppLifecycleStateChanged);
      await settle(tester);
    }

    Future<void> open(
      WidgetTester tester,
      Widget page, {
      bool? allowed = true,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      recorder = _FakePcmSource();
      if (allowed != null) recorder.permission.complete(allowed);
      final mic = ShotDetector(source: recorder, permission: recorder);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            shotDetectorProvider.overrideWithValue(mic),
          ],
          child: MaterialApp(
            localizationsDelegates: const [_Strings()],
            home: page,
          ),
        ),
      );
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(recorder.recording, isFalse, reason: 'the page is closed');
      // The session's mode is put back a little later (iOS).
      await tester.pump(const Duration(seconds: 1));
    }

    double level(WidgetTester tester) =>
        tester.widget<MicLevelMeter>(find.byType(MicLevelMeter)).level;

    testWidgets('the mic test lets go, and listens again on the way back',
        (tester) async {
      await open(tester, const MicTestScreen());
      recorder.stream.add(_bang());
      await settle(tester);
      expect(level(tester), greaterThan(0));

      await go(tester, _hide);
      expect(recorder.recording, isFalse);
      expect(recorder.stops, 1);

      await go(tester, _show);
      expect(recorder.recording, isTrue);
      expect(recorder.starts, 2);
      expect(level(tester), 0, reason: 'heard before, not now');
      recorder.stream.add(_bang());
      await settle(tester);
      expect(level(tester), greaterThan(0), reason: 'the meter moves again');

      // And as often as it takes.
      await go(tester, [..._hide, ..._show]);
      expect(recorder.recording, isTrue);
      expect((recorder.starts, recorder.stops), (3, 2));
      await close(tester);
    });

    testWidgets('Auto-configure stops and shows what it has heard',
        (tester) async {
      await open(tester, const AutoConfigureScreen());
      await tester.tap(find.text('autoConfig.start'));
      await settle(tester);
      recorder.stream.add(_bang());
      await settle(tester);
      expect(find.text('autoConfig.apply'), findsNothing);

      await go(tester, _hide);
      expect(recorder.recording, isFalse);

      await go(tester, _show);
      expect(recorder.recording, isFalse, reason: 'the user taps Start');
      expect(recorder.starts, 1);
      expect(find.text('autoConfig.start'), findsOneWidget);
      expect(find.text('autoConfig.apply'), findsOneWidget);

      await tester.tap(find.text('autoConfig.start'));
      await settle(tester);
      expect(recorder.recording, isTrue);
      expect(find.text('autoConfig.listening'), findsOneWidget);
      await close(tester);
    });

    testWidgets('the mic test says so when it can not listen on the way back',
        (tester) async {
      await open(tester, const MicTestScreen());
      recorder.stream.add(_bang());
      await settle(tester);
      await go(tester, _hide);
      recorder.failsToStart = true;
      await go(tester, _show);
      expect(find.text('errors.micStartFailed'), findsOneWidget);
      expect(level(tester), 0, reason: 'nothing is heard');

      recorder.failsToStart = false;
      await tester.tap(find.text('common.tryAgain'));
      await settle(tester);
      expect(recorder.recording, isTrue);
      await close(tester);
    });

    testWidgets('Auto-configure stops also when the recorder fails to close',
        (tester) async {
      await open(tester, const AutoConfigureScreen());
      await tester.tap(find.text('autoConfig.start'));
      await settle(tester);
      recorder.stream.add(_bang());
      await settle(tester);
      recorder.failsToStop = true;
      await go(tester, [..._hide, ..._show]);
      expect(find.text('autoConfig.start'), findsOneWidget);
      expect(find.text('autoConfig.apply'), findsOneWidget);
      await close(tester);
    });

    for (final page in const [MicTestScreen(), AutoConfigureScreen()]) {
      final auto = page is AutoConfigureScreen;

      testWidgets('$page: something that only covers the app changes nothing',
          (tester) async {
        await open(tester, page);
        if (auto) await tester.tap(find.text('autoConfig.start'));
        await settle(tester);
        await go(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        expect(recorder.recording, isTrue);
        expect((recorder.starts, recorder.stops), (1, 0));
        await close(tester);
      });

      for (final allowed in [true, false]) {
        testWidgets(
            '$page: left while the system asks for the microphone '
            '(allowed: $allowed)', (tester) async {
          await open(tester, page, allowed: null);
          if (auto) await tester.tap(find.text('autoConfig.start'));
          await settle(tester);
          expect(recorder.asked, 1);

          await go(tester, _hide);
          recorder.permission.complete(allowed);
          await settle(tester);
          expect(recorder.recording, isFalse, reason: 'nobody is looking');

          await go(tester, _show);
          expect(recorder.recording, allowed && !auto);
          expect(recorder.asked, allowed && !auto ? 2 : 1,
              reason: 'a refusal is not asked about again');
          expect(find.text('mic.refused'),
              allowed ? findsNothing : findsOneWidget);
          if (auto) expect(find.text('autoConfig.start'), findsOneWidget);
          await close(tester);
        });
      }

      // The mic test was refused; Auto-configure waits for a tap on Start.
      testWidgets('$page: one that does not listen does not start',
          (tester) async {
        await open(tester, page, allowed: auto);
        final before = recorder.asked;
        await go(tester, [..._hide, ..._show]);
        expect(recorder.asked, before);
        expect(recorder.starts, 0);
        await close(tester);
      });
    }
  });

  for (final calibration in [false, true]) {
    testWidgets(
      'leaving ${calibration ? 'auto configure' : 'mic test'} stops active recording',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final recorder = _FakePcmSource()..permission.complete(true);
        final mic = ShotDetector(source: recorder, permission: recorder);
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              shotDetectorProvider.overrideWithValue(mic),
            ],
            child: MaterialApp(
              navigatorKey: navigator,
              localizationsDelegates: const [_Strings()],
              home: const Scaffold(body: Text('Settings')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        unawaited(
          navigator.currentState!.push<void>(
            MaterialPageRoute<void>(
              builder: (_) => calibration
                  ? const AutoConfigureScreen()
                  : const MicTestScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (calibration) {
          await tester.tap(find.text('autoConfig.start'));
          await tester.pumpAndSettle();
          expect(find.text('autoConfig.stop'), findsOneWidget);
        }
        expect(recorder.recording, isTrue);
        expect(recorder.stream.hasListener, isTrue);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        // Let the unawaited recorder teardown started by dispose finish.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        expect(find.text('Settings'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(recorder.recording, isFalse);
        expect(recorder.stops, 1);
        expect(recorder.stream.hasListener, isFalse);

        final disposing = mic.dispose();
        await tester.pump();
        await disposing;
        await recorder.stream.close();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      },
    );

    for (final (granted, pendingOwner) in [
      (true, false),
      (false, false),
      (true, true),
    ]) {
      testWidgets(
        'leaving ${calibration ? 'auto configure' : 'mic test'} during permission request (granted: $granted, pending owner: $pendingOwner)',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final recorder = _FakePcmSource();
          final mic = ShotDetector(source: recorder, permission: recorder);
          final owner = pendingOwner ? mic.startMonitoring() : null;
          final page = ValueNotifier<bool>(true);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                shotDetectorProvider.overrideWithValue(mic),
              ],
              child: MaterialApp(
                localizationsDelegates: const [_Strings()],
                home: ValueListenableBuilder<bool>(
                  valueListenable: page,
                  builder: (_, show, child) => !show
                      ? const SizedBox()
                      : calibration
                      ? const AutoConfigureScreen()
                      : const MicTestScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (calibration) {
            await tester.tap(find.text('autoConfig.start'));
            await tester.pump();
          }
          page.value = false;
          await tester.pump();
          recorder.permission.complete(granted);
          await tester.pump();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await owner;
          expect(recorder.recording, pendingOwner);
          expect(recorder.starts, granted ? 1 : 0);
          expect(recorder.stops, pendingOwner ? 0 : recorder.starts);
          expect(recorder.stream.hasListener, pendingOwner);
          final disposing = mic.dispose();
          await tester.pump();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump();
          await disposing;
          await tester.pump(const Duration(seconds: 1));
          page.dispose();
        },
      );
    }
  }
  testWidgets('auto configure Stop releases the mic without leaving the page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final recorder = _FakePcmSource()..permission.complete(true);
    final mic = ShotDetector(source: recorder, permission: recorder);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          shotDetectorProvider.overrideWithValue(mic),
        ],
        child: const MaterialApp(
          localizationsDelegates: [_Strings()],
          home: AutoConfigureScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('autoConfig.start'));
    await tester.pumpAndSettle();
    expect(recorder.recording, isTrue);
    expect(recorder.stream.hasListener, isTrue);

    await tester.tap(find.text('autoConfig.stop'));
    await tester.pumpAndSettle();
    // The screen waits for both the recorder and its calibration subscription.
    for (
      var i = 0;
      i < 5 && find.text('autoConfig.start').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }
    expect(find.byType(AutoConfigureScreen), findsOneWidget);
    expect(recorder.recording, isFalse);
    expect(recorder.stops, 1);
    expect(recorder.stream.hasListener, isFalse);
    expect(find.text('autoConfig.start'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    final disposing = mic.dispose();
    await tester.pump();
    await disposing;
    await recorder.stream.close();
    await tester.pump(const Duration(seconds: 1));
  });

  test('a new page waits for the previous microphone to be released', () async {
    final recorder = _FakePcmSource();
    final mic = ShotDetector(source: recorder, permission: recorder);
    final owner = Object();
    final opening = mic.startMonitoring(owner: owner);
    final leaving = mic.release(owner);
    final reopening = mic.startCalibration();
    recorder.permission.complete(true);
    await Future.wait([opening, leaving, reopening]);
    expect(recorder.starts, 2);
    expect(recorder.stops, 1);
    expect(recorder.recording, isTrue);
    await mic.dispose();
    expect(recorder.stops, 2);
  });

  test(
    'concurrent stop calls wait for pending startup and release once',
    () async {
      final recorder = _FakePcmSource();
      final mic = ShotDetector(source: recorder, permission: recorder);
      final pending = mic.startMonitoring();
      final first = mic.stop();
      final second = mic.stop();
      await Future<void>.delayed(Duration.zero);
      recorder.permission.complete(true);
      await Future.wait([pending, first, second]);
      expect(recorder.recording, isFalse);
      expect(recorder.stops, 1);
      await mic.dispose();
    },
  );
}
