// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_slider.dart';
import 'package:simple_shot_timer/widgets/sheet_scroll.dart';

const _platforms = [TargetPlatform.android, TargetPlatform.iOS];

/// Issue #160: a drag down closes a bottom sheet from anywhere on it, also
/// from the list it holds.
void main() {
  final title = find.text('Title');
  final rows = find.byType(ListView);

  late List<int> tapped;
  late double value;

  double scrolled(WidgetTester tester) => tester
      .state<ScrollableState>(
          find.descendant(of: rows, matching: find.byType(Scrollable)))
      .position
      .pixels;

  /// Opens a sheet of 400 dp with a title and [count] rows of 50 dp. The
  /// phone takes a finger that has moved [slop] for a drag: 18 is Flutter's
  /// own value, 8 that of many Android phones.
  Future<void> open(
    WidgetTester tester, {
    required TargetPlatform platform,
    required int count,
    double slop = kTouchSlop,
  }) async {
    tapped = [];
    value = 50;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: buildAppTheme(
        Brightness.light,
        highContrast: false,
        platform: platform,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(gestureSettings: DeviceGestureSettings(touchSlop: slop)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => SizedBox(
                height: 400,
                child: Column(
                  children: [
                    const SizedBox(height: 50, child: Text('Title')),
                    Expanded(
                      child: SheetScroll(
                        child: ListView(
                          children: [
                            StatefulBuilder(
                              builder: (_, set) => AppSlider(
                                value: value,
                                min: 0,
                                max: 100,
                                onChanged: (v) => set(() => value = v),
                              ),
                            ),
                            for (var i = 0; i < count; i++)
                              InkWell(
                                onTap: () => tapped.add(i),
                                child: SizedBox(
                                  height: 50,
                                  child: Center(child: Text('Row $i')),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(title, findsOneWidget);
  }

  /// Moves a finger [by] from [from], in steps as a finger does it.
  Future<TestGesture> move(WidgetTester tester, Offset from, Offset by) async {
    final finger = await tester.startGesture(from);
    for (var i = 1; i <= 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await finger.moveBy(by / 20, timeStamp: Duration(milliseconds: 16 * i));
    }
    await tester.pump();
    return finger;
  }

  /// Lets go of [finger] after it has rested, so nothing is flung.
  Future<void> letGo(WidgetTester tester, TestGesture finger) async {
    await finger.up(timeStamp: const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  for (final platform in _platforms) {
    for (final slop in [8.0, kTouchSlop]) {
      group('$platform, a drag from $slop on:', () {
        testWidgets('down closes it, whether the rows fit or not',
            (tester) async {
          for (final count in [2, 30]) {
            await open(tester, platform: platform, count: count, slop: slop);
            // On a row, and at the foot, which is empty with two rows.
            for (final from in [
              tester.getCenter(find.text('Row 1')),
              tester.getRect(rows).bottomCenter - const Offset(0, 10),
            ]) {
              if (title.evaluate().isEmpty) {
                await tester.tap(find.text('Open'));
                await tester.pumpAndSettle();
              }
              await letGo(
                  tester, await move(tester, from, const Offset(0, 300)));
              expect(title, findsNothing, reason: '$count rows, from $from');
            }
          }
        });

        testWidgets('it follows the finger as it does by its title',
            (tester) async {
          await open(tester, platform: platform, count: 30, slop: slop);
          final open0 = tester.getTopLeft(title).dy;
          final byTitle =
              await move(tester, tester.getCenter(title), const Offset(0, 120));
          final moved = tester.getTopLeft(title).dy - open0;
          expect(moved, greaterThan(90));
          await letGo(tester, byTitle);
          expect(tester.getTopLeft(title).dy, open0, reason: 'not far enough');

          final byRow = await move(tester, tester.getCenter(find.text('Row 1')),
              const Offset(0, 120));
          expect(tester.getTopLeft(title).dy - open0, closeTo(moved, 12));
          expect(scrolled(tester), 0);
          await letGo(tester, byRow);
          expect(tester.getTopLeft(title).dy, open0, reason: 'not far enough');
        });

        testWidgets('scrolled rows go back to their top first', (tester) async {
          await open(tester, platform: platform, count: 30, slop: slop);
          final at = tester.getCenter(rows);
          await letGo(tester, await move(tester, at, const Offset(0, -200)));
          expect(scrolled(tester), greaterThan(150));
          expect(title, findsOneWidget);

          // Far more than it takes to the top: the sheet stays.
          await letGo(tester, await move(tester, at, const Offset(0, 330)));
          expect(scrolled(tester), 0);
          expect(title, findsOneWidget);

          await letGo(tester, await move(tester, at, const Offset(0, 330)));
          expect(title, findsNothing);
        });

        testWidgets('taps and drags to the side stay with the rows',
            (tester) async {
          await open(tester, platform: platform, count: 30, slop: slop);
          await tester.tap(find.text('Row 2'));
          await tester.pumpAndSettle();
          expect(tapped, [2]);

          final slider = tester.getCenter(find.byType(AppSlider));
          await letGo(tester, await move(tester, slider, const Offset(90, 20)));
          expect(value, greaterThan(60));
          expect(title, findsOneWidget);
        });
      });
    }
  }

  testWidgets('outside a sheet it changes nothing', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SheetScroll(
        child: ListView(children: const [SizedBox(height: 2000)]),
      ),
    ));
    await tester.drag(rows, const Offset(0, -100));
    await tester.pump();
    expect(scrolled(tester), greaterThan(50));
    expect(tester.takeException(), isNull);
  });
}
