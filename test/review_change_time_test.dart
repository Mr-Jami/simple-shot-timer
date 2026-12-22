// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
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
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/widgets/shot_badge.dart';

import 'roboto.dart';

/// One saved string, kept as the database keeps it: a write changes what
/// the next read returns.
class _Store implements DatabaseService {
  _Store(this.string);

  TimerString string;

  /// Every list of shots that was written.
  final writes = <List<Shot>>[];

  /// Makes the next writes of shots fail.
  bool failing = false;

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) async {
    if (failing) throw Exception('disk full');
    writes.add(shots);
    string = string.copyWith(shots: shots);
  }

  @override
  Future<void> updateStringMeta(
    int id, {
    String? label,
    String? notes,
    int? penaltyMs,
  }) async {
    string = string.copyWith(label: label, notes: notes, penaltyMs: penaltyMs);
  }

  @override
  Future<TimerString?> getString(int id) async => string;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _saveFailed = 'Your changes couldn’t be saved. Please try again.';

/// Issue #118: in Review a tap on a shot changes its time.
void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs overflow the
  // stats on a 360 dp screen.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _Store store;

  final dialog = find.byType(AlertDialog);
  final field = find.descendant(of: dialog, matching: find.byType(TextField));
  final save = find.widgetWithText(FilledButton, 'Save');

  Finder row(String time) => find.widgetWithText(ListTile, time);

  /// Opens Review for a string with [shots], each a time and, for a par
  /// drill with repeats, its cycle. Those at the places in [byHand] were
  /// added by hand.
  Future<void> open(
    WidgetTester tester, {
    List<(int ms, int cycle)> shots = const [(1000, 1), (2000, 1), (3000, 1)],
    Set<int> byHand = const {},
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 1600 * 3);
    addTearDown(tester.view.reset);
    store = _Store(TimerString(
      id: 1,
      createdAt: DateTime(2026, 12, 22),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [
        for (var i = 0; i < shots.length; i++)
          Shot(
            id: 10 + i,
            stringId: 1,
            index: i,
            timeMs: shots[i].$1,
            manual: byHand.contains(i),
            cycleIndex: shots[i].$2,
          ),
      ],
    ));
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(store)],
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
        home: ReviewScreen(stringId: 1),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Add').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
  }

  /// Taps the row of the shot at [time], types [text] and taps Save.
  Future<void> change(WidgetTester tester, String time, String text) async {
    await tester.tap(row(time));
    await tester.pumpAndSettle();
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  List<int> times(List<Shot> shots) => [for (final s in shots) s.timeMs];

  /// What a swipe does once its row has closed, which can be after a tap on
  /// another shot has opened the dialog: the shot at [ms] in [cycle] is gone
  /// from the database, and the page reads the string again. The shots that
  /// are left have new ids, as after every write to the database.
  Future<void> deleteMeanwhile(
    WidgetTester tester,
    int ms, {
    int cycle = 1,
  }) async {
    final left = [
      for (final s in store.string.shots)
        if (s.timeMs != ms || s.cycleIndex != cycle) s,
    ];
    expect(left, hasLength(store.string.shots.length - 1));
    store.string = store.string.copyWith(shots: [
      for (var i = 0; i < left.length; i++)
        left[i].copyWith(id: 50 + i, index: i),
    ]);
    ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)))
        .invalidate(stringByIdProvider(1));
    await tester.pumpAndSettle();
  }

  bool outlined(WidgetTester tester, String time) => tester
      .widget<ShotBadge>(
        find.descendant(of: row(time), matching: find.byType(ShotBadge)),
      )
      .manual;

  testWidgets('every shot shows the pencil, and a tap opens its time',
      (tester) async {
    await open(tester);

    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(3));
    // A screen reader hears what the tap does.
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(row('2.00s')).label, contains('Change time'));
    semantics.dispose();

    await tester.tap(row('2.00s'));
    await tester.pumpAndSettle();

    expect(find.descendant(of: dialog, matching: find.text('Change time')),
        findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, '2.00');
    expect(find.text('Range: 0.00s – 999.99s'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(store.writes, isEmpty);
  });

  testWidgets(
      'a new time is saved, the shot moves to its place and shows as added '
      'by hand', (tester) async {
    await open(tester);
    expect(outlined(tester, '2.00s'), isFalse);

    await change(tester, '2.00s', '3,5');

    expect(dialog, findsNothing);
    final shots = store.writes.single;
    expect(times(shots), [1000, 3000, 3500]);
    expect([for (final s in shots) s.manual], [false, false, true]);
    expect([for (final s in shots) s.index], [0, 1, 2]);
    // The list follows: the shot is last now, half a second after the one
    // before it, and its badge is the outlined one.
    expect(row('2.00s'), findsNothing);
    expect(
      tester.getTopLeft(row('3.50s')).dy,
      greaterThan(tester.getTopLeft(row('3.00s')).dy),
    );
    expect(
      find.descendant(of: row('3.50s'), matching: find.text('split 0.50s')),
      findsOneWidget,
    );
    expect(outlined(tester, '3.50s'), isTrue);
    expect(outlined(tester, '3.00s'), isFalse);
    expect(find.text('Shots (3)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a time before the first shot makes it the first',
      (tester) async {
    await open(tester);

    await change(tester, '3.00s', '0.4');

    expect(times(store.writes.single), [400, 1000, 2000]);
    expect(
        [for (final s in store.writes.single) s.manual], [true, false, false]);
    expect(
      find.descendant(of: row('0.40s'), matching: find.text('first')),
      findsOneWidget,
    );
  });

  for (final same in ['2.00', '2', '2,0']) {
    testWidgets('Save with the same time ("$same") writes nothing',
        (tester) async {
      await open(tester);

      await change(tester, '2.00s', same);

      expect(dialog, findsNothing);
      expect(store.writes, isEmpty);
      // Still the time the microphone measured.
      expect(outlined(tester, '2.00s'), isFalse);
    });
  }

  // A measured time has a digit more than the field shows: 3.891 s reads
  // "3.89".
  for (final same in [null, '3.89', '3,890']) {
    final how = same == null ? 'untouched' : 'typed again as "$same"';
    testWidgets('a measured time, $how, keeps its last digit and its badge',
        (tester) async {
      await open(tester, shots: [(1000, 1), (3891, 1)]);

      await tester.tap(row('3.89s'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, '3.89');
      if (same != null) {
        await tester.enterText(field, same);
        await tester.pumpAndSettle();
      }
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(store.writes, isEmpty);
      expect(store.string.shots.last.timeMs, 3891);
      expect(outlined(tester, '3.89s'), isFalse);
    });
  }

  testWidgets('a measured time changed by one hundredth is saved',
      (tester) async {
    await open(tester, shots: [(1000, 1), (3891, 1)]);

    await change(tester, '3.89s', '3.9');

    expect(times(store.writes.single), [1000, 3900]);
    expect(store.writes.single.last.manual, isTrue);
  });

  testWidgets(
      'a time past the range is saved as the 999.99 s the field shows for it',
      (tester) async {
    // What the old Add dialog saved for "999999999999999999999999".
    await open(tester, shots: [(1500, 1), (9223372036854775807, 1)]);

    await tester.tap(find.byIcon(Icons.edit_outlined).last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '999.99');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(times(store.writes.single), [1500, 999990]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel writes nothing', (tester) async {
    await open(tester);

    await tester.tap(row('2.00s'));
    await tester.pumpAndSettle();
    await tester.enterText(field, '9');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(store.writes, isEmpty);
    expect(row('2.00s'), findsOneWidget);
  });

  testWidgets('what is no time from 0 to 999.99 s cannot be saved',
      (tester) async {
    await open(tester);

    await tester.tap(row('2.00s'));
    await tester.pumpAndSettle();
    await tester.enterText(field, '1000');
    await tester.pumpAndSettle();

    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(save, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(store.writes, isEmpty);
  });

  testWidgets('with par repeats the shot stays in its cycle', (tester) async {
    await open(tester, shots: [(1000, 1), (1800, 1), (900, 2), (1500, 2)]);

    // Later than every shot of the first cycle, and still in the second.
    await change(tester, '0.90s', '1,9');

    final shots = store.writes.single;
    expect(
      [for (final s in shots) (s.cycleIndex, s.timeMs)],
      [(1, 1000), (1, 1800), (2, 1500), (2, 1900)],
    );
    expect([for (final s in shots) s.index], [0, 1, 2, 3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a save that fails says so, and the list stays as it was',
      (tester) async {
    await open(tester);
    store.failing = true;

    await change(tester, '2.00s', '3,5');

    expect(find.text(_saveFailed), findsOneWidget);
    expect(store.writes, isEmpty);
    expect(row('2.00s'), findsOneWidget);
    expect(row('3.50s'), findsNothing);
    expect(tester.takeException(), isNull);

    // The next one works.
    store.failing = false;
    await change(tester, '2.00s', '3,5');
    expect(times(store.writes.single), [1000, 3000, 3500]);
  });

  testWidgets('an added shot that cannot be saved says so too', (tester) async {
    await open(tester);
    store.failing = true;

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text(_saveFailed), findsOneWidget);
    expect(find.text('Shots (3)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the label typed a moment before is saved while the time is asked '
      'for, and the right shot is changed', (tester) async {
    await open(tester);

    await tester.enterText(find.widgetWithText(TextField, 'Label'), 'Bill');
    await tester.tap(row('2.00s'));
    await tester.pumpAndSettle();
    // The label's save comes with the dialog open, and has the string read
    // again.
    await tester.pump(ReviewScreen.autosaveDelay);
    await tester.pumpAndSettle();
    expect(store.string.label, 'Bill');

    await tester.enterText(field, '2,6');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(times(store.writes.single), [1000, 2600, 3000]);
    expect(store.string.label, 'Bill');
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Label'))
          .controller!
          .text,
      'Bill',
    );
  });

  group('a shot swiped away just before the tap', () {
    const five = [(1000, 1), (2000, 1), (3000, 1), (4000, 1), (5550, 1)];

    for (final (gone, what, left) in [
      (5550, 'the last one', [1000, 2000, 3200, 4000]),
      (1000, 'one before the tapped shot', [2000, 3200, 4000, 5550]),
    ]) {
      testWidgets('stays deleted when the new time is saved: $what',
          (tester) async {
        await open(tester, shots: five);

        await tester.tap(row('3.00s'));
        await tester.pumpAndSettle();
        await deleteMeanwhile(tester, gone);
        await tester.enterText(field, '3,2');
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();

        final shots = store.writes.single;
        expect(times(shots), left);
        expect(
          [
            for (final s in shots)
              if (s.manual) s.timeMs
          ],
          [3200],
        );
        expect([for (final s in shots) s.index], [0, 1, 2, 3]);
        expect(find.text('Shots (4)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('with par repeats the shot of the tapped cycle is changed',
        (tester) async {
      await open(tester, shots: [(1000, 1), (2000, 1), (1000, 2), (2000, 2)]);

      // The second cycle's first shot.
      await tester.tap(row('1.00s').last);
      await tester.pumpAndSettle();
      await deleteMeanwhile(tester, 2000);
      await tester.enterText(field, '1,5');
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(
        [for (final s in store.writes.single) (s.cycleIndex, s.timeMs)],
        [(1, 1000), (2, 1500), (2, 2000)],
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('when it is the tapped shot itself, nothing is written',
        (tester) async {
      await open(tester);

      await tester.tap(row('2.00s'));
      await tester.pumpAndSettle();
      await deleteMeanwhile(tester, 2000);
      await tester.enterText(field, '2,6');
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(store.writes, isEmpty);
      expect(find.text('Shots (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
      'of a detected shot and one added by hand at the same time, the one '
      'tapped is changed', (tester) async {
    await open(tester, shots: [(1000, 1), (1000, 1), (3000, 1)], byHand: {1});

    // The second of the two, the one added by hand.
    await tester.tap(row('1.00s').last);
    await tester.pumpAndSettle();
    await tester.enterText(field, '2');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(
      [for (final s in store.writes.single) (s.timeMs, s.manual)],
      [(1000, false), (2000, true), (3000, false)],
    );
  });
}
