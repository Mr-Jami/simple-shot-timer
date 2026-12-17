// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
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

class _FakePcmSource implements PcmSource, MicPermission {
  final permission = Completer<bool>();
  final stream = StreamController<PcmChunk>.broadcast();
  bool recording = false;
  int starts = 0;
  int stops = 0;
  @override
  Future<bool> hasPermission() => permission.future;
  @override
  Future<PcmSession> start() async {
    starts++;
    recording = true;
    return PcmSession(chunks: stream.stream, sampleRateHz: 44100);
  }

  @override
  Future<void> stop() async {
    if (!recording) return;
    recording = false;
    stops++;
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

void main() {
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
