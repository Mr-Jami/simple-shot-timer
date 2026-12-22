// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/utils/shot_time.dart';
import 'package:simple_shot_timer/widgets/string_summary_grid.dart';

import 'roboto.dart';

/// The stat tiles of a string on a 360 dp phone, as Review lays them out:
/// every time stays on one line inside its tile, however long it is (issue
/// #114). Measured in Roboto, as the tab labels are.
void main() {
  setUpAll(loadRoboto);
  setUp(rootBundle.clear);

  TimerString string(List<int> shots, {int penaltyMs = 0}) => TimerString(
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
      );

  Future<void> pumpTiles(WidgetTester tester, TimerString string) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(Brightness.dark, highContrast: false),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        // The padding of Review.
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [StringSummaryGrid(string: string)],
        ),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('TOTAL').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(find.text('TOTAL'), findsOneWidget);
  }

  /// Whether the text of [finder] is drawn smaller than its style asks for.
  bool shrunk(WidgetTester tester, Finder finder) =>
      tester.getRect(finder).width < tester.getSize(finder).width - 0.01;

  /// No tile is overflowed, and every text lies inside its tile.
  void expectAllInside(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    final tiles = find.descendant(
      of: find.byType(StringSummaryGrid),
      matching: find.byType(Container),
    );
    expect(tiles, findsNWidgets(6));
    for (final tile in tiles.evaluate()) {
      final box = tester.getRect(find.byWidget(tile.widget)).inflate(0.01);
      final texts = find.descendant(
        of: find.byWidget(tile.widget),
        matching: find.byType(Text),
      );
      expect(texts, findsNWidgets(2));
      for (final text in texts.evaluate()) {
        final rect = tester.getRect(find.byWidget(text.widget));
        expect(
          box.contains(rect.topLeft) && box.contains(rect.bottomRight),
          isTrue,
          reason: '${(text.widget as Text).data} at $rect leaves $box',
        );
        // One line: the label takes 16 dp, the time 28 dp.
        expect(rect.height, lessThan(30));
      }
    }
  }

  testWidgets('the longest time that can be typed is shown at full size',
      (tester) async {
    await pumpTiles(tester, string([1500, maxShotTimeMs]));

    expect(find.text('999.99s'), findsOneWidget);
    expect(shrunk(tester, find.text('999.99s')), isFalse);
    expectAllInside(tester);
  });

  testWidgets('a total made longer by a penalty shrinks into its tile',
      (tester) async {
    await pumpTiles(tester, string([1500, maxShotTimeMs], penaltyMs: 21000));

    expect(shrunk(tester, find.text('1020.99s')), isTrue);
    expectAllInside(tester);
  });

  testWidgets('the times of a string the old dialog broke stay in their tiles',
      (tester) async {
    // "999999999999999999999999", as it was saved, and a penalty of 21 s.
    await pumpTiles(
      tester,
      string([1500, 9223372036854775807], penaltyMs: 21000),
    );

    // The total has wrapped around to a negative time of 20 characters.
    final total = find.textContaining('-92233720368547');
    expect(total, findsOneWidget);
    expect(shrunk(tester, total), isTrue);
    expectAllInside(tester);
  });
}
