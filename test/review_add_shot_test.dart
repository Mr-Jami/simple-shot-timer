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
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';

import 'roboto.dart';

/// One saved string, kept as the database keeps it: a write changes what
/// the next read returns.
class _Store implements DatabaseService {
  _Store(this.string);

  TimerString string;

  /// Every list of shots that was written.
  final writes = <List<Shot>>[];

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) async {
    writes.add(shots);
    string = string.copyWith(shots: shots);
  }

  @override
  Future<TimerString?> getString(int id) async => string;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _range = 'Range: 0.00s – 999.99s';

/// Issues #114 and #130: Add in Review takes a time from 0 to 999.99 s,
/// typed with a point or a comma, and nothing else.
void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs overflow the
  // stats on a 360 dp screen.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _Store store;

  final dialog = find.byType(AlertDialog);
  final field = find.descendant(of: dialog, matching: find.byType(TextField));
  final add = find.widgetWithText(FilledButton, 'Add');

  /// Opens Review for a string with [shots] and taps Add.
  Future<void> openAdd(
    WidgetTester tester, {
    List<int> shots = const [1500],
    int penaltyMs = 0,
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
          Shot(stringId: 1, index: i, timeMs: shots[i]),
      ],
      penaltyMs: penaltyMs,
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
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(field, findsOneWidget);
  }

  /// Types [text] and waits until the line under the field has changed:
  /// while it fades, the range is there twice.
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  String? error(WidgetTester tester) =>
      tester.widget<TextField>(field).decoration!.errorText;

  bool canAdd(WidgetTester tester) =>
      tester.widget<FilledButton>(add).onPressed != null;

  testWidgets('Add opens with a time after the last shot and the range',
      (tester) async {
    await openAdd(tester);

    expect(tester.widget<TextField>(field).controller!.text, '1.70');
    expect(find.text(_range), findsOneWidget);
    expect(error(tester), isNull);
    expect(canAdd(tester), isTrue);
  });

  for (final typed in ['1,25', '1.25']) {
    testWidgets('"$typed" adds a shot at 1.25 s', (tester) async {
      await openAdd(tester);

      await type(tester, typed);
      expect(error(tester), isNull);
      await tester.tap(add);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      final shots = store.writes.single;
      expect([for (final s in shots) s.timeMs], [1250, 1500]);
      expect([for (final s in shots) s.manual], [true, false]);
      expect([for (final s in shots) s.index], [0, 1]);
      expect(find.widgetWithText(ListTile, '1.25s'), findsOneWidget);
      expect(find.text('Shots (2)'), findsOneWidget);
    });
  }

  // The inputs of issue #114, then 306 digits (a number as it is read, and
  // none once it is in milliseconds) and no number at all. Where the range
  // ends is tested with the parser, in shot_time_test.dart.
  for (final typed in [
    '999999999999999999999999',
    '1000000',
    '-5',
    '9' * 400,
    'Infinity',
    'NaN',
    '9' * 306,
    'abc',
  ]) {
    final name = typed.length > 30 ? '${typed.length} digits' : '"$typed"';
    testWidgets('$name is not added, and the range becomes the error',
        (tester) async {
      await openAdd(tester);

      await type(tester, typed);
      expect(error(tester), _range);
      expect(find.text(_range), findsOneWidget);
      expect(canAdd(tester), isFalse);

      // Neither the button nor the keyboard's Done gets it through.
      await tester.tap(add, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(tester.takeException(), isNull);

      // The dialog is still there to be corrected.
      await type(tester, '2');
      expect(error(tester), isNull);
      expect(canAdd(tester), isTrue);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(store.writes, isEmpty);
      expect(find.text('Shots (1)'), findsOneWidget);
    });
  }

  testWidgets('an empty field cannot be added and is no error yet',
      (tester) async {
    await openAdd(tester);

    await type(tester, '');
    expect(error(tester), isNull);
    expect(find.text(_range), findsOneWidget);
    expect(canAdd(tester), isFalse);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(store.writes, isEmpty);
  });

  testWidgets('the ends of the range are added: 0 and 999.99', (tester) async {
    await openAdd(tester);
    await type(tester, '0');
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect([for (final s in store.writes.last) s.timeMs], [0, 1500]);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await type(tester, '999,99');
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect([for (final s in store.writes.last) s.timeMs], [0, 1500, 999990]);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the keyboard's Done adds a time that is allowed",
      (tester) async {
    await openAdd(tester);

    await type(tester, '2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect([for (final s in store.writes.single) s.timeMs], [1500, 2000]);
  });

  testWidgets('a string the old dialog broke opens, and takes a real time',
      (tester) async {
    // What "999999999999999999999999" was saved as, with a penalty on top.
    await openAdd(tester, shots: [1500, 9223372036854775807], penaltyMs: 21000);

    // No later time can be typed than the range allows.
    expect(tester.widget<TextField>(field).controller!.text, '999.99');
    expect(error(tester), isNull);

    await type(tester, '2,1');
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(
      [for (final s in store.writes.single) s.timeMs],
      [1500, 2100, 9223372036854775807],
    );
    expect(tester.takeException(), isNull);
  });
}
