// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/home_screen.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/utils/shot_time.dart';

import 'roboto.dart';
import 'timer_harness.dart';

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

const _hint = 'Nothing was saved. Adjust sensitivity or add a shot by hand.';

/// Issue #118: after a run, Add shot on the Timer asks for the time and
/// starts from the time of STOP. Nothing is saved until a time is given.
void main() {
  setUpAll(loadRoboto);
  setUp(rootBundle.clear);

  final dialog = find.byType(AlertDialog);
  final field = find.descendant(of: dialog, matching: find.byType(TextField));
  final addShot = find.widgetWithText(OutlinedButton, 'Add shot');
  final add = find.widgetWithText(FilledButton, 'Add');

  /// Pumps the Timer tab, set to an instant start.
  Future<TimerHarness> pumpTimer(WidgetTester tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
    ]);
    await h.container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(delayMode: DelayMode.instant));

    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light, highContrast: false),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(
          body: HomeScreen(),
          // The room the tab bar takes in the app.
          bottomNavigationBar: SafeArea(child: SizedBox(height: 72)),
        ),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('START').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return h;
  }

  /// Taps START or STOP and lets the run it starts or ends settle.
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// A run of 120 ms and more, with the shots [fired] heard in it. In real
  /// time: the clock of a run is a real stopwatch.
  Future<void> run(
    WidgetTester tester,
    TimerHarness h, {
    List<int> fired = const [],
  }) async {
    await tap(tester, 'START');
    expect(find.text('STOP'), findsOneWidget);
    fired.forEach(h.source.fire);
    await tester.pump();
    sleep(const Duration(milliseconds: 120));
    await tap(tester, 'STOP');
    await tester.pumpAndSettle();
  }

  String typed(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.text;

  testWidgets(
      'after a run without shots, Add shot asks for the time and starts '
      'from the time of STOP', (tester) async {
    final h = await pumpTimer(tester);
    await run(tester, h);

    // The screen of a run that detected nothing, as it was.
    expect(find.text('No shots detected'), findsOneWidget);
    expect(find.text(_hint), findsOneWidget);
    expect(h.store.strings, isEmpty);

    await tester.tap(addShot);
    await tester.pumpAndSettle();

    // The tap alone adds nothing and saves nothing.
    expect(h.state.shots, isEmpty);
    expect(h.store.strings, isEmpty);
    expect(find.descendant(of: dialog, matching: find.text('Add shot')),
        findsOneWidget);
    // The 120 ms of the run, give or take the millisecond a wait may lack.
    expect(h.timer.stopTimeMs, greaterThanOrEqualTo(110));
    expect(typed(tester), shotTimeUnit.editText(h.timer.stopTimeMs));
    expect(find.text('Range: 0.00s – 999.99s'), findsOneWidget);
  });

  testWidgets('Cancel adds no shot and saves nothing', (tester) async {
    final h = await pumpTimer(tester);
    await run(tester, h);

    await tester.tap(addShot);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(h.state.nothingRecorded, isTrue);
    expect(h.store.strings, isEmpty);
    expect(find.text('No shots detected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a typed "1,25" saves the run with one shot at 1.25 s',
      (tester) async {
    final h = await pumpTimer(tester);
    await run(tester, h);

    await tester.tap(addShot);
    await tester.pumpAndSettle();
    await tester.enterText(field, '1,25');
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    final shot = h.store.strings.single.shots.single;
    expect(shot.timeMs, 1250);
    expect(shot.manual, isTrue);
    expect(h.state.savedStringId, h.store.strings.single.id);
    // The result takes the place of "No shots detected", and can be opened.
    expect(find.text('No shots detected'), findsNothing);
    expect(find.text('TOTAL'), findsOneWidget);
    // FIRST has the unit that SPLIT has (issue #132).
    expect(find.text('1.25s'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Review'))
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long time stays on one line at the largest text',
      (tester) async {
    final h = await pumpTimer(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await run(tester, h);
    for (final typed in ['123.45', '247.9']) {
      await tester.tap(addShot);
      await tester.pumpAndSettle();
      await tester.enterText(field, typed);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
    }

    for (final (label, time) in [('FIRST', '123.45s'), ('SPLIT', '124.45s')]) {
      final value = tester.renderObject<RenderParagraph>(find.text(time));
      expect(value.size.width,
          closeTo(value.getMaxIntrinsicWidth(double.infinity), 1),
          reason: '$time is broken into two lines');
      // In its third of the row, under its label.
      final box = tester.getRect(find.text(time));
      expect(box.width, lessThanOrEqualTo(360 / 3), reason: time);
      expect(box.center.dx, closeTo(tester.getCenter(find.text(label)).dx, 1),
          reason: time);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'after a run with a shot, the field starts from the time of STOP and '
      'the typed time goes to its place', (tester) async {
    final h = await pumpTimer(tester);
    // A shot the fake reports at 5 s. The run itself is stopped long before:
    // its real clock has only run for the time the test took.
    await run(tester, h, fired: [5000]);
    final detected = h.state.shots.single.timeMs;
    expect(detected, inInclusiveRange(4000, 5000));
    final id = h.store.strings.single.id;

    await tester.tap(addShot);
    await tester.pumpAndSettle();
    expect(h.timer.stopTimeMs, lessThan(detected));
    expect(typed(tester), shotTimeUnit.editText(h.timer.stopTimeMs));

    await tester.enterText(field, '0.5');
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();

    final saved = h.store.strings.single;
    expect(saved.id, id);
    expect([for (final s in saved.shots) s.timeMs], [500, detected]);
    expect([for (final s in saved.shots) s.manual], [true, false]);
    expect([for (final s in h.state.shots) s.timeMs], [500, detected]);
    expect(tester.takeException(), isNull);
  });
}
