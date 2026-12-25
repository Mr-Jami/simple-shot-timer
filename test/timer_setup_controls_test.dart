// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/timer_setup_sheet.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

import 'drill_controls_driver.dart';
import 'timer_harness.dart';

/// The drill controls in Timer setup: what each one shows, stores and leaves
/// alone. Written when they were built into the Settings tab, so that their
/// moves, into the drill editor (issue #107) and into the sheet (issue
/// #115), change nothing here.

/// Every setting that is no drill field, away from its default.
const _other = AppSettings(
  echoFilterMs: 120,
  bandFilterEnabled: false,
  bandLowHz: 450,
  bandHighHz: 8000,
  beepVolume: 0.35,
  audioLatencyOffsetMs: 80,
  visualFlash: false,
  hapticOnBeep: true,
  themeMode: AppThemeMode.dark,
  historyCap: 100,
  sensitivityPercent: 42,
);

void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  late ProviderContainer container;
  late SharedPreferences prefs;

  AppSettings settings() => container.read(settingsProvider);

  /// Opens Timer setup over [initial], tall enough to show every drill
  /// control at once.
  Future<void> pumpSetup(
    WidgetTester tester, [
    AppSettings initial = const AppSettings(),
  ]) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1600);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await SettingsService(prefs).save(initial);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    container = TimerHarness(prefs).container;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => openTimerSetup(context, ref),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Open').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  /// Taps the value of [label], which reads [shown], and types [typed].
  Future<void> type(
    WidgetTester tester,
    String label,
    String shown,
    String typed,
  ) async {
    await tester.tap(readout(label, shown));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), typed);
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('the drill mode shows the times it needs and is stored',
      (tester) async {
    await pumpSetup(tester);
    expect(settings().drillMode, DrillMode.standard);
    expect(find.text('PAR TIME'), findsNothing);
    expect(find.text('STAGE TIME'), findsNothing);

    await pick(tester, 'Par');
    expect(settings().drillMode, DrillMode.par);
    expect(find.text('PAR TIME'), findsOneWidget);
    expect(readout('Duration', '2.0s'), findsOneWidget);
    expect(readout('Repeat count', '1 beep'), findsOneWidget);
    expect(find.text('STAGE TIME'), findsNothing);

    await pick(tester, 'Stage');
    expect(settings().drillMode, DrillMode.stage);
    expect(find.text('STAGE TIME'), findsOneWidget);
    expect(readout('Duration', '60s'), findsOneWidget);
    expect(find.text('PAR TIME'), findsNothing);
    expect(find.text('Repeat count'), findsNothing);

    await pick(tester, 'Standard');
    expect(settings().drillMode, DrillMode.standard);
    expect(find.text('Duration'), findsNothing);
    // Written to the phone, not only held in memory.
    expect(SettingsService(prefs).load().drillMode, DrillMode.standard);
  });

  testWidgets('the start delay shows the sliders of its kind', (tester) async {
    await pumpSetup(tester);
    expect(settings().delayMode, DelayMode.random);
    expect(readout('Random min', '1.0s'), findsOneWidget);
    expect(readout('Random max', '4.0s'), findsOneWidget);
    expect(find.text('Fixed delay'), findsNothing);

    await pick(tester, 'Fixed');
    expect(settings().delayMode, DelayMode.fixed);
    expect(readout('Fixed delay', '2.0s'), findsOneWidget);
    expect(find.text('Random min'), findsNothing);
    expect(find.text('Random max'), findsNothing);

    await pick(tester, 'Instant');
    expect(settings().delayMode, DelayMode.instant);
    expect(find.text('Fixed delay'), findsNothing);
    expect(find.text('Random min'), findsNothing);

    // The values of a kind that is not showing are kept for its return.
    await pick(tester, 'Random');
    expect(readout('Random min', '1.0s'), findsOneWidget);
    expect(readout('Random max', '4.0s'), findsOneWidget);
    expect(settings().fixedDelayMs, 2000);
  });

  testWidgets('the random delay never has its shortest above its longest',
      (tester) async {
    await pumpSetup(tester);

    // Below the longest, the shortest moves alone.
    await type(tester, 'Random min', '1.0s', '1.5');
    expect(settings().randomDelayMinMs, 1500);
    expect(settings().randomDelayMaxMs, 4000);

    // Past it, it takes the longest along, typed or dragged.
    await type(tester, 'Random min', '1.5s', '6');
    expect(settings().randomDelayMinMs, 6000);
    expect(settings().randomDelayMaxMs, 6000);
    await slide(tester, 'Random min', 7000);
    expect(settings().randomDelayMinMs, 7000);
    expect(settings().randomDelayMaxMs, 7000);

    // And the longest takes the shortest down with it.
    await type(tester, 'Random max', '7.0s', '2');
    expect(settings().randomDelayMaxMs, 2000);
    expect(settings().randomDelayMinMs, 2000);
    await slide(tester, 'Random max', 1000);
    expect(settings().randomDelayMaxMs, 1000);
    expect(settings().randomDelayMinMs, 1000);

    // Above the shortest, the longest moves alone.
    await slide(tester, 'Random max', 3000);
    expect(settings().randomDelayMaxMs, 3000);
    expect(settings().randomDelayMinMs, 1000);
    final stored = SettingsService(prefs).load();
    expect(stored.randomDelayMinMs, 1000);
    expect(stored.randomDelayMaxMs, 3000);
  });

  testWidgets('more than one par beep brings up the rest between them',
      (tester) async {
    await pumpSetup(tester, const AppSettings(drillMode: DrillMode.par));
    expect(find.text('Interval between beeps'), findsNothing);

    // The count reads as beeps in its row and as a number where it is typed.
    await type(tester, 'Repeat count', '1 beep', '3');
    expect(settings().parRepeatCount, 3);
    expect(readout('Repeat count', '3 beeps'), findsOneWidget);
    expect(readout('Interval between beeps', '5.0s'), findsOneWidget);

    await type(tester, 'Interval between beeps', '5.0s', '0');
    expect(settings().parIntervalMs, 0);

    await slide(tester, 'Repeat count', 1);
    expect(settings().parRepeatCount, 1);
    expect(find.text('Interval between beeps'), findsNothing);
    // Kept for the next time there is more than one beep.
    expect(settings().parIntervalMs, 0);
  });

  testWidgets('a dragged time settles on half seconds, a count does not',
      (tester) async {
    await pumpSetup(
      tester,
      const AppSettings(
        drillMode: DrillMode.par,
        delayMode: DelayMode.fixed,
        parRepeatCount: 2,
      ),
    );

    // 2.38 s is 2.4 s in tenths, close enough to 2.5 s to land there.
    await slide(tester, 'Duration', 2380);
    expect(settings().parDurationMs, 2500);
    // 2.24 s is 2.2 s in tenths, and too far from 2.0 s and 2.5 s.
    await slide(tester, 'Duration', 2240);
    expect(settings().parDurationMs, 2200);
    await slide(tester, 'Fixed delay', 3620);
    expect(settings().fixedDelayMs, 3500);
    await slide(tester, 'Interval between beeps', 880);
    expect(settings().parIntervalMs, 1000);

    await slide(tester, 'Repeat count', 7.4);
    expect(settings().parRepeatCount, 7);

    // The stage time moves in whole seconds.
    await pick(tester, 'Stage');
    await slide(tester, 'Duration', 61400);
    expect(settings().stageDurationMs, 61000);
  });

  testWidgets('a typed time is kept in tenths and inside its range',
      (tester) async {
    await pumpSetup(
      tester,
      const AppSettings(
        drillMode: DrillMode.par,
        delayMode: DelayMode.fixed,
      ),
    );

    // Typed, a time takes any tenth: no half seconds here.
    await type(tester, 'Duration', '2.0s', '2,26');
    expect(settings().parDurationMs, 2300);
    await type(tester, 'Duration', '2.3s', '45');
    expect(settings().parDurationMs, AppSettings.parDurationMaxMs);
    await type(tester, 'Duration', '30.0s', '0');
    expect(settings().parDurationMs, AppSettings.parDurationMinMs);
    await type(tester, 'Fixed delay', '2.0s', '12.5');
    expect(settings().fixedDelayMs, AppSettings.delayMaxMs);
    await type(tester, 'Repeat count', '1 beep', '99');
    expect(settings().parRepeatCount, AppSettings.parRepeatMax);

    await pick(tester, 'Stage');
    await type(tester, 'Duration', '60s', '500');
    expect(settings().stageDurationMs, AppSettings.stageDurationMaxMs);
    // Not a number: nothing changes.
    await type(tester, 'Duration', '200s', 'abc');
    expect(settings().stageDurationMs, AppSettings.stageDurationMaxMs);
    await type(tester, 'Duration', '200s', 'Infinity');
    expect(tester.takeException(), isNull);
    expect(settings().stageDurationMs, AppSettings.stageDurationMaxMs);

    // A number far past the range is the longest time, not the shortest.
    await type(tester, 'Duration', '200s', '60');
    await type(tester, 'Duration', '60s', '99999999999999999999');
    expect(settings().stageDurationMs, AppSettings.stageDurationMaxMs);
    await type(tester, 'Duration', '200s', '-99999999999999999999');
    expect(settings().stageDurationMs, AppSettings.stageDurationMinMs);
    // So is one that is too large for a number once it is in milliseconds.
    await type(tester, 'Duration', '1s', '9' * 306);
    expect(tester.takeException(), isNull);
    expect(settings().stageDurationMs, AppSettings.stageDurationMaxMs);
  });

  testWidgets('the drill controls change no other setting', (tester) async {
    await pumpSetup(tester, _other);
    Map<String, Object?> stored() =>
        {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final before = settings();
    final storedBefore = stored();

    await pick(tester, 'Par');
    await pick(tester, 'Fixed');
    await slide(tester, 'Fixed delay', 3000);
    await type(tester, 'Duration', '2.0s', '4.5');
    await type(tester, 'Repeat count', '1 beep', '4');
    await slide(tester, 'Interval between beeps', 8000);
    await pick(tester, 'Random');
    await slide(tester, 'Random min', 500);
    await slide(tester, 'Random max', 2500);
    await pick(tester, 'Stage');
    await slide(tester, 'Duration', 90000);

    final after = settings();
    expect(
      DrillConfig.fromSettings(after),
      DrillConfig.fromSettings(const AppSettings(
        drillMode: DrillMode.stage,
        delayMode: DelayMode.random,
        fixedDelayMs: 3000,
        randomDelayMinMs: 500,
        randomDelayMaxMs: 2500,
        parDurationMs: 4500,
        parRepeatCount: 4,
        parIntervalMs: 8000,
        stageDurationMs: 90000,
        // No control here sets it: it is in Settings, under Shot detection.
        sensitivityPercent: 42,
      )),
    );
    // What is stored is what the sheet shows.
    expect(
      DrillConfig.fromSettings(SettingsService(prefs).load()),
      DrillConfig.fromSettings(after),
    );
    expect(stored(), isNot(storedBefore));
    // With the drill of before put back, nothing is left that differs.
    await container
        .read(settingsProvider.notifier)
        .updateDrill((_) => DrillConfig.fromSettings(before));
    expect(stored(), storedBefore);
  });
}
