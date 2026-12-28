// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/calibration_shot.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/screens/auto_configure_screen.dart';
import 'package:simple_shot_timer/services/shot_detector.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';

import 'roboto.dart';

/// A detector that hears what the test sends to [captures].
class _Detector extends Fake implements ShotDetector {
  final captures = StreamController<CalibrationShot>.broadcast(sync: true);

  @override
  Stream<CalibrationShot> get calibrationEvents => captures.stream;

  @override
  Future<void> startCalibration({double minPeak = 0.10, Object? owner}) async {}

  @override
  Future<void> release(Object owner) async {}
}

const _shot = CalibrationShot(
    peakAmplitude: 0.8, lowEdgeHz: 400, highEdgeHz: 6000, dominantHz: 1500);

/// The card with the suggested settings, on a small phone in every language.
void main() {
  setUpAll(loadRoboto);
  setUp(rootBundle.clear);

  for (final locale in kSupportedAppLocales) {
    final code = locale.code;
    testWidgets('$code: a suggestion fits and can be declined', (tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final detector = _Detector();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          shotDetectorProvider.overrideWithValue(detector),
        ],
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light, highContrast: false),
          locale: Locale(code),
          supportedLocales: [
            for (final l in kSupportedAppLocales) Locale(l.code)
          ],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const AutoConfigureScreen(),
        ),
      ));
      // AppLocalizations reads its JSON from the asset bundle: real I/O.
      final screen = find.byType(AutoConfigureScreen);
      for (var i = 0; screen.evaluate().isEmpty && i < 200; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      final tr = AppLocalizations.of(tester.element(screen)).t;

      await tester.tap(find.text(tr('autoConfig.start')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        detector.captures.add(_shot);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr('autoConfig.stop')));
      // The end of the subscription to the captures comes in real time.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text(tr('autoConfig.apply')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The band in the units of the language (issue #132).
      final (hz, khz) = code == 'ru' ? ('Гц', 'кГц') : ('Hz', 'kHz');
      expect(find.textContaining(RegExp('^[0-9]+ $hz – [0-9.]+ $khz\$')),
          findsOneWidget);
      if (code == 'ru') {
        expect(find.text('Учтено записей: 3 из 3'), findsOneWidget);
      }

      await tester.tap(find.text(tr('autoConfig.dismiss')));
      await tester.pumpAndSettle();
      expect(find.text(tr('autoConfig.apply')), findsNothing);
      expect(screen, findsOneWidget);
    });
  }
}
