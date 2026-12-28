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
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/big_time_display.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// What History and Review read and write, over the strings the timer saved.
class _Db implements DatabaseService {
  _Db(this.store);
  final MemoryStore store;

  @override
  Future<List<TimerString>> listStrings(
          {int limit = 200, int offset = 0}) async =>
      [...store.strings.reversed];

  @override
  Future<TimerString?> getString(int id) async =>
      store.strings.where((s) => s.id == id).firstOrNull;

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) =>
      store.replaceShots(stringId, shots);

  @override
  Future<void> updateStringMeta(int id,
      {String? label, String? notes, int? penaltyMs}) async {
    final at = store.strings.indexWhere((s) => s.id == id);
    store.strings[at] = store.strings[at]
        .copyWith(label: label, notes: notes, penaltyMs: penaltyMs);
  }

  @override
  Future<TimerString?> takeString(int id) async {
    final at = store.strings.indexWhere((s) => s.id == id);
    return at < 0 ? null : store.strings.removeAt(at);
  }

  @override
  Future<void> restoreString(TimerString s) async => store.strings.add(s);

  @override
  Future<void> deleteAll() async => store.strings.clear();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Issue #160: the result of a run stays on the Timer tab until the next
/// START, wherever the user goes meanwhile, and shows its string as it is
/// saved by then.
void main() {
  setUpAll(loadRoboto);
  setUp(rootBundle.clear);

  final total = find.text('TOTAL');
  final ready = find.text('Ready');

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) => tap(
        tester,
        find.descendant(
          of: find.byType(AppNavigationBar),
          matching: find.text(name),
        ),
      );

  Future<void> press(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// A run with a shot heard at about [shotMs].
  Future<void> run(WidgetTester tester, TimerHarness h, int shotMs) async {
    await press(tester, 'START');
    h.source.fire(shotMs);
    await tester.pump(const Duration(milliseconds: 50));
    await press(tester, 'STOP');
    await tester.pumpAndSettle();
    expect(total, findsOneWidget);
  }

  Future<TimerHarness> pumpApp(WidgetTester tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360, 780) * 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await SettingsService(prefs)
        .save(const AppSettings(delayMode: DelayMode.instant));
    late final TimerHarness h;
    h = TimerHarness(prefs, overrides: [
      databaseProvider.overrideWith((_) => _Db(h.store)),
    ]);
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
        home: const MainShell(),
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

  testWidgets('on every other tab and in Review, until the next START',
      (tester) async {
    final h = await pumpApp(tester);
    await run(tester, h, 5000);
    final saved = find.textContaining('Saved ');
    expect(saved, findsOneWidget);

    for (final name in ['Settings', 'Drills', 'History', 'Video']) {
      await tab(tester, name);
      expect(total.hitTestable(), findsNothing);
      await tab(tester, 'Timer');
      expect(total.hitTestable(), findsOneWidget, reason: 'after $name');
      expect(saved, findsOneWidget);
    }
    await tap(tester, find.text('Review'));
    expect(find.byType(ReviewScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(total, findsOneWidget);

    await press(tester, 'START');
    expect(total, findsNothing);
    expect(h.phase, TimerPhase.running);
    expect(h.state.shots, isEmpty);
    await press(tester, 'STOP');
    await tester.pumpAndSettle();
    expect(find.text('No shots detected'), findsOneWidget);
    // One that detected nothing stays too: Add shot can still save it.
    await tab(tester, 'Settings');
    await tab(tester, 'Timer');
    expect(find.text('No shots detected'), findsOneWidget);
  });

  testWidgets('a time changed in Review shows in the result', (tester) async {
    final h = await pumpApp(tester);
    await run(tester, h, 5000);
    await tap(tester, find.text('Review'));
    await tester.scrollUntilVisible(find.byIcon(Icons.edit_outlined), 200,
        scrollable: find
            .descendant(
              of: find.byType(ReviewScreen),
              matching: find.byType(Scrollable),
            )
            .first);
    await tap(tester, find.byIcon(Icons.edit_outlined));
    await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '7.25');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(total, findsOneWidget);
    expect(h.state.shots.single.timeMs, 7250);
    expect(find.textContaining('7.25'), findsWidgets);
  });

  testWidgets('a penalty given in Review counts in the result', (tester) async {
    final h = await pumpApp(tester);
    await run(tester, h, 5000);
    final before = h.state.totalMs;
    await tap(tester, find.text('Review'));
    await tap(tester, find.byTooltip('Add 1 s of penalty'));
    await tap(tester, find.byTooltip('Add 1 s of penalty'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final string = h.store.strings.single;
    expect(string.penaltyMs, 2000);
    expect(h.state.totalMs, before + 2000);
    // The same total as on the other two tabs that show it.
    expect(h.state.totalMs, string.totalTimeMs);
    final shown = tester.widget<BigTimeDisplay>(find.byType(BigTimeDisplay));
    expect(shown.timeMs, string.totalTimeMs);
    // The times of the shots are what they were.
    expect(h.state.firstShotMs, before);

    // Taken back, and the next string has none.
    await tap(tester, find.text('Review'));
    await tap(tester, find.byTooltip('Remove 1 s of penalty'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(h.state.totalMs, before + 1000);
    await run(tester, h, 4000);
    expect(h.state.penaltyMs, 0);
  });

  group('it goes with its string', () {
    testWidgets('deleted in Review, and Undo brings the string back',
        (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h, 5000);
      await tap(tester, find.text('Review'));
      await tap(tester, find.byType(PopupMenuButton<bool>));
      await tap(tester, find.text('Delete'));
      expect(find.byType(ReviewScreen), findsNothing);
      expect(total, findsNothing);
      expect(ready, findsOneWidget);
      expect(h.store.strings, isEmpty);

      await tap(tester, find.text('Undo'));
      expect(h.store.strings, hasLength(1));
      expect(find.textContaining('Last '), findsOneWidget);
    });

    testWidgets('deleted in History, but not with another string',
        (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h, 3000);
      await run(tester, h, 5000);
      await tab(tester, 'History');
      // The older one, below.
      await tester.drag(find.byType(Dismissible).at(1), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(h.store.strings.single.id, h.state.savedStringId);
      await tab(tester, 'Timer');
      expect(total, findsOneWidget);

      await tab(tester, 'History');
      await tester.drag(find.byType(Dismissible).first, const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tab(tester, 'Timer');
      expect(total, findsNothing);
      expect(ready, findsOneWidget);
    });

    testWidgets('when History is cleared', (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h, 5000);
      await tab(tester, 'History');
      await tap(tester, find.byType(PopupMenuButton<String>).first);
      await tap(tester, find.text('Clear all…'));
      await tap(
        tester,
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            )
            .last,
      );
      expect(h.store.strings, isEmpty);
      await tab(tester, 'Timer');
      expect(ready, findsOneWidget);
    });
  });
}
