// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/screens/history_screen.dart';
import 'package:simple_shot_timer/screens/undo_flows.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/widgets/string_tile.dart';

import 'roboto.dart';

/// The saved strings, newest first, as the database lists them.
class _Db implements DatabaseService {
  _Db(this.strings);

  List<TimerString> strings;

  /// How long the database takes over a delete: on a phone the swipe is
  /// over before it.
  var deleteTime = const Duration(milliseconds: 50);

  /// The next delete, or the next write of a string, throws.
  var failing = false;

  final restored = <TimerString>[];

  void _mayFail() {
    if (!failing) return;
    failing = false;
    throw Exception('disk full');
  }

  @override
  Future<List<TimerString>> listStrings(
          {int limit = 200, int offset = 0}) async =>
      [...strings];

  @override
  Future<TimerString?> takeString(int id) async {
    await Future<void>.delayed(deleteTime);
    _mayFail();
    final at = strings.indexWhere((s) => s.id == id);
    return at < 0 ? null : strings.removeAt(at);
  }

  @override
  Future<void> restoreString(TimerString s) async {
    _mayFail();
    restored.add(s);
    strings = [...strings, s]..sort((a, b) => b.id!.compareTo(a.id!));
  }

  @override
  Future<void> deleteAll() async => strings = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Issue #117: a string swiped out of History can be brought back for a few
/// seconds, the list keeps its place, and a screen reader can delete too.
void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs are wider.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _Db db;

  final undo = find.widgetWithText(SnackBarAction, 'Undo');
  final spinner = find.byType(CircularProgressIndicator);

  Finder row(int id) => find.widgetWithText(StringTile, 'Run $id');

  /// The ids of the rows on the screen, from the top.
  List<int> rows(WidgetTester tester) => [
        for (final tile
            in tester.widgetList<StringTile>(find.byType(StringTile)))
          tile.string.id!,
      ];

  /// History with [count] saved strings, the newest (the highest id) first.
  Future<void> open(
    WidgetTester tester, {
    int count = 4,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    addTearDown(tester.view.reset);
    db = _Db([
      for (var id = count; id >= 1; id--)
        TimerString(
          id: id,
          createdAt: DateTime(2026, 12, 22, 10, id),
          drillMode: DrillMode.standard,
          delayMode: DelayMode.instant,
          delayUsedMs: 0,
          pars: const [],
          shots: [Shot(id: id, stringId: id, index: 0, timeMs: 1000 + id)],
          label: 'Run $id',
        ),
    ]);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        supportedLocales: [for (final l in kSupportedAppLocales) l.locale],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(body: HistoryScreen()),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0;
        find.byType(StringTile).evaluate().isEmpty && i < 200;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  /// A swipe from right to left on the row of string [id], until the row
  /// has closed and the database is through with the delete.
  Future<void> swipe(WidgetTester tester, int id) async {
    await tester.drag(row(id), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.pump(db.deleteTime);
    await tester.pumpAndSettle();
  }

  /// Lets [time] pass frame by frame, as on a phone: one long step would
  /// run a timer and then show the frame from before it.
  Future<void> elapse(WidgetTester tester, Duration time) async {
    const frame = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < time; t += frame) {
      await tester.pump(frame);
    }
  }

  /// Lets a snack bar run out, as the end of a test needs it: its timer
  /// must not outlive the page.
  Future<void> letSnackBarGo(WidgetTester tester) async {
    await tester.pump(undoWindow);
    await tester.pumpAndSettle();
  }

  testWidgets('a swipe deletes the string and offers Undo for five seconds',
      (tester) async {
    await open(tester);

    await swipe(tester, 3);

    expect(tester.takeException(), isNull);
    expect(rows(tester), [4, 2, 1]);
    expect(find.text('String deleted'), findsOneWidget);
    expect(undo, findsOneWidget);
    expect(db.strings.map((s) => s.id), [4, 2, 1]);

    // Still there shortly before the five seconds are over, gone after.
    await elapse(tester, undoWindow - const Duration(milliseconds: 500));
    expect(undo, findsOneWidget);
    await elapse(tester, const Duration(seconds: 1));
    expect(find.text('String deleted'), findsNothing);
    expect(undo, findsNothing);
    expect(rows(tester), [4, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 2, 1]);
    expect(db.restored, isEmpty);
  });

  testWidgets('the row is gone when its swipe ends, before the database',
      (tester) async {
    await open(tester);
    // Slow enough to see every frame in between.
    db.deleteTime = const Duration(seconds: 1);

    await tester.drag(row(3), const Offset(-300, 0));
    // Frame by frame: Flutter throws in the frame after a swipe has ended
    // if the row is built again, and the list must never give way to a
    // spinner.
    for (var ms = 0; ms < 900; ms += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      expect(spinner, findsNothing);
    }
    expect(rows(tester), [4, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 3, 2, 1]);
    expect(find.text('String deleted'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(spinner, findsNothing);
    expect(rows(tester), [4, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 2, 1]);
    await letSnackBarGo(tester);
  });

  testWidgets('Undo puts the string back at its place', (tester) async {
    await open(tester);
    await swipe(tester, 3);

    await tester.tap(undo);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(rows(tester), [4, 3, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 3, 2, 1]);
    expect(db.restored.single.label, 'Run 3');
    expect(db.restored.single.shots.single.timeMs, 1003);
    expect(find.text('String deleted'), findsNothing);
    expect(spinner, findsNothing);
  });

  testWidgets('Undo tapped while the database is still deleting works too',
      (tester) async {
    await open(tester);
    db.deleteTime = const Duration(seconds: 2);

    await tester.drag(row(3), const Offset(-300, 0));
    // The row slides out and closes; the database needs longer.
    await tester.pumpAndSettle();
    expect(rows(tester), [4, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 3, 2, 1]);
    await tester.tap(undo);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(db.restored.single.id, 3);
    expect(rows(tester), [4, 3, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 3, 2, 1]);
  });

  testWidgets('the list keeps its place when a row far down is deleted',
      (tester) async {
    await open(tester, count: 30);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final offset = list.position.pixels;
    expect(offset, greaterThan(500));
    final onScreen = rows(tester);
    final swiped = onScreen[onScreen.length ~/ 2];

    await swipe(tester, swiped);

    expect(tester.takeException(), isNull);
    expect(spinner, findsNothing);
    expect(list.position.pixels, offset);
    expect(rows(tester), isNot(contains(swiped)));
    expect(rows(tester).first, onScreen.first);

    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(list.position.pixels, offset);
    expect(rows(tester).take(onScreen.length), onScreen);
  });

  testWidgets('a second delete takes the Undo of the first', (tester) async {
    await open(tester);
    await swipe(tester, 3);
    await swipe(tester, 2);

    expect(find.text('String deleted'), findsOneWidget);
    expect(undo, findsOneWidget);
    await tester.tap(undo);
    await tester.pumpAndSettle();

    expect(rows(tester), [4, 2, 1]);
    expect(db.restored.single.id, 2);
    // No second bar was waiting behind the first.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('each row has a Delete action for a screen reader',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);

    final node = tester.getSemantics(row(3));
    // One node with what the row says, its tap and the action.
    expect(node.label, contains('Run 3'));
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    final actions = [
      for (final id in data.customSemanticsActionIds ?? const <int>[])
        CustomSemanticsAction.getAction(id)!,
    ];
    expect(actions.map((a) => a.label), ['Delete']);

    tester.semantics
        .customAction(find.semantics.byLabel(RegExp('Run 3')), actions.single);
    await tester.pumpAndSettle();
    await tester.pump(db.deleteTime);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(rows(tester), [4, 2, 1]);
    expect(db.strings.map((s) => s.id), [4, 2, 1]);
    expect(find.text('String deleted'), findsOneWidget);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(rows(tester), [4, 3, 2, 1]);
    semantics.dispose();
  });

  testWidgets('with a screen reader the Undo stays until it is dismissed',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);

    await swipe(tester, 3);
    await tester.pump(undoWindow * 3);
    await tester.pumpAndSettle();

    expect(undo, findsOneWidget);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(rows(tester), [4, 3, 2, 1]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a delete that fails shows the string again and says so',
      (tester) async {
    await open(tester);
    db.failing = true;

    await swipe(tester, 3);

    expect(tester.takeException(), isNull);
    expect(rows(tester), [4, 3, 2, 1]);
    expect(find.text('The string couldn’t be deleted. Try again.'),
        findsOneWidget);
    // Nothing was deleted, so there is nothing to undo.
    expect(undo, findsNothing);
    expect(find.text('String deleted'), findsNothing);
    await letSnackBarGo(tester);
  });

  testWidgets('an Undo that fails says so', (tester) async {
    await open(tester);
    await swipe(tester, 3);
    db.failing = true;

    await tester.tap(undo);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(rows(tester), [4, 2, 1]);
    expect(find.text('The string couldn’t be brought back.'), findsOneWidget);
    await letSnackBarGo(tester);
  });

  for (final locale in kSupportedAppLocales) {
    testWidgets(
        'in ${locale.code} Undo stands beside the text on a small '
        'phone', (tester) async {
      await open(tester, locale: locale.locale);
      await swipe(tester, 3);

      final bar = find.byType(SnackBar);
      final text = find.descendant(of: bar, matching: find.byType(Text)).first;
      final action = find.byType(SnackBarAction);
      // On one line: below the text, the bar would be twice as high.
      expect(
        tester.getCenter(action).dy,
        closeTo(tester.getCenter(text).dy, 2),
      );
      expect(tester.getSize(bar).height, lessThan(60));
      expect(tester.takeException(), isNull);
      await letSnackBarGo(tester);
    });
  }

  testWidgets('with text at twice its size Undo goes below the text',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, locale: const Locale('de'));
    await swipe(tester, 3);

    final bar = find.byType(SnackBar);
    final text = find.descendant(of: bar, matching: find.byType(Text)).first;
    // The text has the width of the bar and stays on one line; beside
    // Undo it would break inside "Durchgang".
    expect(
      tester.getCenter(find.byType(SnackBarAction)).dy,
      greaterThan(tester.getBottomLeft(text).dy),
    );
    final line = tester.widget<Text>(text).data!;
    expect(line, 'Durchgang gelöscht');
    expect(
      tester.getSize(text).height,
      lessThan(2 * tester.getSize(find.text('Run 4')).height),
    );
    expect(tester.takeException(), isNull);
    await letSnackBarGo(tester);
  });

  testWidgets('Clear all takes the Undo away', (tester) async {
    await open(tester);
    await swipe(tester, 3);
    expect(undo, findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all…'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete all'));
    await tester.pumpAndSettle();

    expect(undo, findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('No strings yet.'), findsOneWidget);
    expect(db.strings, isEmpty);
    expect(db.restored, isEmpty);
  });
}
