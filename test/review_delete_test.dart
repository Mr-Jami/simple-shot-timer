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
import 'package:simple_shot_timer/providers/string_provider.dart';
import 'package:simple_shot_timer/screens/history_screen.dart';
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/screens/undo_flows.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/widgets/string_tile.dart';

import 'roboto.dart';

/// The saved strings, newest first, kept as the database keeps them: a
/// write changes what the next read returns, and gives the shots new ids.
class _Db implements DatabaseService {
  _Db(this.strings);

  List<TimerString> strings;

  /// What was asked of the database, in the order it got there.
  final log = <String>[];

  /// How long the database takes over a write of shots. Its answer never
  /// comes within the frame that asked: the database is on another thread.
  /// A fake that answers at once could fail a delete before the swiped row
  /// has left the list, which no phone can do.
  var writeTime = Duration.zero;

  /// The next write of shots throws.
  var failing = false;

  final restored = <TimerString>[];
  var _nextShotId = 100;

  TimerString string(int id) => strings.firstWhere((s) => s.id == id);

  List<int> times(int id) => [for (final s in string(id).shots) s.timeMs];

  /// Other shots for the string [id], saved from somewhere else.
  void saveElsewhere(int id, List<int> times) =>
      _put(string(id).copyWith(shots: [
        for (final (i, ms) in times.indexed)
          Shot(id: _nextShotId++, stringId: id, index: i, timeMs: ms),
      ]));

  void _put(TimerString changed) => strings = [
        for (final s in strings) s.id == changed.id ? changed : s,
      ];

  @override
  Future<List<TimerString>> listStrings(
          {int limit = 200, int offset = 0}) async =>
      [...strings];

  @override
  Future<TimerString?> getString(int id) async =>
      strings.where((s) => s.id == id).firstOrNull;

  @override
  Future<void> updateStringMeta(
    int id, {
    String? label,
    String? notes,
    int? penaltyMs,
  }) async {
    log.add('meta');
    _put(string(id).copyWith(label: label, notes: notes, penaltyMs: penaltyMs));
  }

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) async {
    await Future<void>.delayed(writeTime);
    if (failing) {
      failing = false;
      throw Exception('disk full');
    }
    log.add('shots ${[for (final s in shots) s.timeMs]}');
    _put(string(stringId).copyWith(shots: [
      for (final s in shots) s.copyWith(id: _nextShotId++, stringId: stringId),
    ]));
  }

  @override
  Future<TimerString?> takeString(int id) async {
    log.add('take');
    final at = strings.indexWhere((s) => s.id == id);
    return at < 0 ? null : strings.removeAt(at);
  }

  @override
  Future<void> restoreString(TimerString s) async {
    restored.add(s);
    strings = [...strings, s]..sort((a, b) => b.id!.compareTo(a.id!));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _saveFailed = 'Your changes couldn’t be saved. Please try again.';

/// Issue #117: Review deletes its string from the top bar, and a shot that
/// was swiped away can be brought back. History is the page below, as in
/// the app.
void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs overflow the
  // stats on a 360 dp screen.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _Db db;
  late ProviderContainer container;

  final undo = find.widgetWithText(SnackBarAction, 'Undo');
  final menu = find.byType(PopupMenuButton<bool>);
  final dialog = find.byType(AlertDialog);
  final review = find.byType(ReviewScreen);

  Finder shot(String time) => find.widgetWithText(ListTile, time);

  /// The times of the shot rows, from the top.
  List<String> shown(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(
          find.descendant(of: review, matching: find.byType(ListTile)),
        ))
          (tile.title! as Text).data!,
      ];

  /// The ids of History's rows, from the top.
  List<int> history(WidgetTester tester) => [
        for (final tile in tester.widgetList<StringTile>(
          find.byType(StringTile, skipOffstage: false),
        ))
          tile.string.id!,
      ];

  /// History with three strings, and Review open for the second, which has
  /// shots at 1, 2 and 3 s.
  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 1600 * 3);
    addTearDown(tester.view.reset);
    db = _Db([
      for (var id = 3; id >= 1; id--)
        TimerString(
          id: id,
          createdAt: DateTime(2026, 12, 22, 10, id),
          drillMode: DrillMode.standard,
          delayMode: DelayMode.instant,
          delayUsedMs: 0,
          pars: const [],
          shots: [
            for (var i = 0; i < 3; i++)
              Shot(
                id: id * 10 + i,
                stringId: id,
                index: i,
                timeMs: 1000 * (i + 1),
              ),
          ],
          label: 'Run $id',
        ),
    ]);
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: HistoryScreen()),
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
    await tester.tap(find.widgetWithText(StringTile, 'Run 2'));
    await tester.pumpAndSettle();
    expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
    expect(tester.takeException(), isNull);
  }

  /// A swipe from right to left on the row of the shot at [time], until
  /// the row has closed and the write is through.
  Future<void> swipe(WidgetTester tester, String time) async {
    await tester.drag(shot(time), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.pump(db.writeTime);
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

  group('Delete in the top bar', () {
    testWidgets('is the one entry of a menu, in the colour of a delete',
        (tester) async {
      await open(tester);

      await tester.tap(menu);
      await tester.pumpAndSettle();

      final entries = find.byType(PopupMenuItem<bool>);
      expect(entries, findsOneWidget);
      final text = tester.widget<Text>(
        find.descendant(of: entries, matching: find.text('Delete')),
      );
      expect(
        text.style!.color,
        Theme.of(tester.element(entries)).colorScheme.error,
      );
      // Nothing is deleted by opening it.
      expect(db.log, isEmpty);
    });

    testWidgets('deletes the string, closes the page and offers Undo below',
        (tester) async {
      await open(tester);

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      // Frame by frame while the page slides away: it shows its string to
      // the end, never that there is none.
      for (var ms = 0; ms < 600; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
        expect(find.text('String not found.'), findsNothing);
      }
      await tester.pumpAndSettle();

      expect(review, findsNothing);
      expect(history(tester), [3, 1]);
      expect(db.strings.map((s) => s.id), [3, 1]);
      expect(find.text('String deleted'), findsOneWidget);
      expect(undo, findsOneWidget);

      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(history(tester), [3, 2, 1]);
      expect(db.times(2), [1000, 2000, 3000]);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Undo brings back what was typed a moment before the delete',
        (tester) async {
      await open(tester);

      await tester.tap(menu);
      await tester.pumpAndSettle();
      // Typed with the menu open, so that nothing has saved it by the tap:
      // the autosave waits longer than the tap takes.
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Label'))
          .controller!
          .text = 'Stage 3';
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Notes'))
          .controller!
          .text = 'Grip slipped';
      expect(db.log, isEmpty);
      await tester.tap(find.text('Delete'));
      // The save has the string read again. That read is over before the
      // delete: one that came after it would find no string, and the page
      // would say so while it slides away.
      for (var ms = 0; ms < 600; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
        expect(find.text('String not found.'), findsNothing);
      }
      await tester.pumpAndSettle();

      // Saved first, deleted after.
      expect(db.log, ['meta', 'take']);
      expect(review, findsNothing);

      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(db.restored.single.label, 'Stage 3');
      expect(db.restored.single.notes, 'Grip slipped');
      expect(find.widgetWithText(StringTile, 'Stage 3'), findsOneWidget);
      // The closed page wrote nothing after the delete.
      expect(db.log, ['meta', 'take']);
    });

    testWidgets('waits for a shot delete that is still being saved',
        (tester) async {
      await open(tester);
      db.writeTime = const Duration(seconds: 3);
      await tester.drag(shot('3.00s'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(db.log, isEmpty);

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // The shots first, then the string: the other way round the shots
      // would be written to a string that is gone.
      expect(tester.takeException(), isNull);
      expect(db.log, ['shots [1000, 2000]', 'take']);
      expect(review, findsNothing);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(db.times(2), [1000, 2000]);
    });

    testWidgets('a string opened again after Undo is the one brought back',
        (tester) async {
      await open(tester);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(undo);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(StringTile, 'Run 2'));
      await tester.pumpAndSettle();

      expect(find.text('String not found.'), findsNothing);
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
      // And it can be changed like any other: its shots are in the
      // database under the old id.
      await swipe(tester, '3.00s');
      expect(db.times(2), [1000, 2000]);
      await letSnackBarGo(tester);
    });
  });

  group('A shot swiped away', () {
    testWidgets('is deleted, with Undo for five seconds', (tester) async {
      await open(tester);

      await swipe(tester, '2.00s');

      expect(tester.takeException(), isNull);
      expect(shown(tester), ['1.00s', '3.00s']);
      expect(find.text('Shots (2)'), findsOneWidget);
      expect(db.times(2), [1000, 3000]);
      expect([for (final s in db.string(2).shots) s.index], [0, 1]);
      expect(find.text('Shot deleted'), findsOneWidget);
      expect(undo, findsOneWidget);

      await elapse(tester, undoWindow - const Duration(milliseconds: 500));
      expect(undo, findsOneWidget);
      await elapse(tester, const Duration(seconds: 1));
      expect(undo, findsNothing);
      expect(db.times(2), [1000, 3000]);
    });

    testWidgets('is gone when its swipe ends, before the database',
        (tester) async {
      await open(tester);
      db.writeTime = const Duration(seconds: 1);

      await tester.drag(shot('3.00s'), const Offset(-300, 0));
      // Frame by frame: Flutter throws in the frame after a swipe has
      // ended if the row is built again.
      for (var ms = 0; ms < 900; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
      expect(shown(tester), ['1.00s', '2.00s']);
      // The header and the stats go by the list as it shows.
      expect(find.text('Shots (2)'), findsOneWidget);
      expect(find.text('3.00s'), findsNothing);
      expect(db.times(2), [1000, 2000, 3000]);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(shown(tester), ['1.00s', '2.00s']);
      expect(db.times(2), [1000, 2000]);
      await letSnackBarGo(tester);
    });

    testWidgets('comes back at its place with Undo', (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');

      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
      expect(find.text('Shots (3)'), findsOneWidget);
      expect(db.times(2), [1000, 2000, 3000]);
      expect([for (final s in db.string(2).shots) s.index], [0, 1, 2]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('is back on the page at once with Undo, before the database',
        (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');
      db.writeTime = const Duration(seconds: 3);

      await tester.tap(undo);
      await elapse(tester, const Duration(milliseconds: 500));
      expect(db.times(2), [1000, 3000]);
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);

      await elapse(tester, const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(db.times(2), [1000, 2000, 3000]);
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
    });

    testWidgets('comes back next to a shot added since', (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');

      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        '2.5',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(db.times(2), [1000, 2500, 3000]);

      await tester.tap(undo);
      await tester.pumpAndSettle();

      // Not the list of before the delete: the new shot stays.
      expect(shown(tester), ['1.00s', '2.00s', '2.50s', '3.00s']);
      expect(db.times(2), [1000, 2000, 2500, 3000]);
    });

    testWidgets('gives its Undo to the next shot swiped away', (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');
      await swipe(tester, '3.00s');

      expect(undo, findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(shown(tester), ['1.00s', '3.00s']);
      expect(db.times(2), [1000, 3000]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('can still be brought back after the page has closed',
        (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(review, findsNothing);
      expect(undo, findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(db.times(2), [1000, 2000, 3000]);
      // History shows the string with its shots again.
      await tester.tap(find.widgetWithText(StringTile, 'Run 2'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
    });

    testWidgets('returns when the delete could not be saved', (tester) async {
      await open(tester);
      db.failing = true;

      await swipe(tester, '2.00s');

      expect(tester.takeException(), isNull);
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
      expect(db.times(2), [1000, 2000, 3000]);
      expect(find.text(_saveFailed), findsOneWidget);
      // Nothing was deleted, so there is nothing to undo.
      expect(undo, findsNothing);
      await letSnackBarGo(tester);
    });

    testWidgets('stays away when an older read comes in before the save',
        (tester) async {
      await open(tester);
      db.writeTime = const Duration(seconds: 3);
      await tester.drag(shot('3.00s'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(shown(tester), ['1.00s', '2.00s']);

      // Something else has the string read again, a saved label for one.
      // The database still holds three shots.
      container.invalidate(stringByIdProvider(2));
      final read = await container.read(stringByIdProvider(2).future);
      expect(read!.shots, hasLength(3));
      await elapse(tester, const Duration(milliseconds: 200));
      expect(db.times(2), [1000, 2000, 3000]);
      expect(shown(tester), ['1.00s', '2.00s']);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(db.times(2), [1000, 2000]);
      expect(shown(tester), ['1.00s', '2.00s']);
      await letSnackBarGo(tester);
    });

    testWidgets('is not brought back by a shot added while it is saved',
        (tester) async {
      await open(tester);
      db.writeTime = const Duration(seconds: 3);
      await tester.drag(shot('3.00s'), const Offset(-300, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      // A little after the last shot that shows, which is the one at 2 s.
      final field =
          find.descendant(of: dialog, matching: find.byType(TextField));
      expect(tester.widget<TextField>(field).controller!.text, '2.20');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      // Both writes, one after the other. With the first one through and
      // read, the page still shows what the second is about to save.
      await elapse(tester, const Duration(milliseconds: 3500));
      expect(db.log, ['shots [1000, 2000]']);
      expect(shown(tester), ['1.00s', '2.00s', '2.20s']);
      await elapse(tester, const Duration(milliseconds: 3500));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(db.log, ['shots [1000, 2000]', 'shots [1000, 2000, 2200]']);
      expect(shown(tester), ['1.00s', '2.00s', '2.20s']);
      await letSnackBarGo(tester);
    });

    testWidgets('leaves the right shot under a tap while it is saved',
        (tester) async {
      await open(tester);
      db.writeTime = const Duration(seconds: 3);
      await tester.drag(shot('1.00s'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(shown(tester), ['2.00s', '3.00s']);

      // The first row is the shot at 2 s now, in the list as it shows.
      await tester.tap(shot('2.00s'));
      await tester.pumpAndSettle();
      final field =
          find.descendant(of: dialog, matching: find.byType(TextField));
      expect(tester.widget<TextField>(field).controller!.text, '2.00');
      await tester.enterText(field, '2.5');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // The deleted shot stays deleted.
      expect(db.log, ['shots [2000, 3000]', 'shots [2500, 3000]']);
      expect(shown(tester), ['2.50s', '3.00s']);
      await letSnackBarGo(tester);
    });

    testWidgets('lets the page show shots that were saved elsewhere later',
        (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');
      expect(shown(tester), ['1.00s', '3.00s']);

      // The video editor, opened from this page, saves other shots.
      db.saveElsewhere(2, [1500, 4000]);
      container.invalidate(stringByIdProvider(2));
      await tester.pumpAndSettle();

      expect(shown(tester), ['1.50s', '4.00s']);
      await letSnackBarGo(tester);
    });

    testWidgets('changes nothing with Undo once its string is gone',
        (tester) async {
      await open(tester);
      await swipe(tester, '2.00s');
      await tester.pageBack();
      await tester.pumpAndSettle();
      // Gone by another way while the Undo still shows: with a screen
      // reader it stays, and the string may be discarded in the video
      // editor meanwhile.
      db.strings.removeWhere((s) => s.id == 2);
      final written = [...db.log];

      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(db.log, written);
      expect(find.text(_saveFailed), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('has a Delete action for a screen reader instead',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);

      final node = tester.getSemantics(shot('2.00s'));
      // One node with what the row says, its tap and the action.
      expect(node.label, contains('2.00s'));
      expect(node.label, contains('Change time'));
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      final actions = [
        for (final id in data.customSemanticsActionIds ?? const <int>[])
          CustomSemanticsAction.getAction(id)!,
      ];
      expect(actions.map((a) => a.label), ['Delete']);

      tester.semantics.customAction(
        find.semantics.byLabel(RegExp(r'2\.00s')),
        actions.single,
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(shown(tester), ['1.00s', '3.00s']);
      expect(db.times(2), [1000, 3000]);
      expect(find.text('Shot deleted'), findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(shown(tester), ['1.00s', '2.00s', '3.00s']);
      semantics.dispose();
    });
  });
}
