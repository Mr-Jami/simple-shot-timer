// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/services/video/hud.dart';
import 'package:simple_shot_timer/widgets/video/clear_area_hint.dart';

void main() {
  const off = HudOptions();
  const on = HudOptions(clearOfButtons: true);
  const elsewhere =
      HudOptions(clearOfButtons: true, corner: HudCorner.bottomRight);

  Future<void> show(WidgetTester tester, HudOptions options,
      {bool reduced = false}) async {
    await tester.pumpWidget(MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 180,
            height: 320,
            child:
                ClearAreaHint(frame: const Size(1080, 1920), options: options),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 250));
  }

  double opacity(WidgetTester tester) =>
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

  /// Until just before it goes, and then just after.
  Future<void> expectItGoes(WidgetTester tester) async {
    expect(opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 2700));
    expect(opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(opacity(tester), 0);
  }

  testWidgets('with the choice on it shows for a moment as it comes up',
      (tester) async {
    await show(tester, on);
    await expectItGoes(tester);
  });

  testWidgets(
      'it shows again when the choice is turned on and for another corner, '
      'not for other choices', (tester) async {
    await show(tester, off);
    expect(opacity(tester), 0);
    await show(tester, on);
    await expectItGoes(tester);
    await show(
        tester, const HudOptions(clearOfButtons: true, style: HudStyle.full));
    expect(opacity(tester), 0);
    await show(tester, elsewhere);
    await expectItGoes(tester);
  });

  testWidgets('it goes at once when the choice is turned off', (tester) async {
    await show(tester, on);
    expect(opacity(tester), 1);
    await show(tester, off);
    expect(opacity(tester), 0);
    // A corner without the choice shows nothing.
    await show(tester, const HudOptions(corner: HudCorner.bottomRight));
    expect(opacity(tester), 0);
  });

  testWidgets('without animations it comes and goes without a fade',
      (tester) async {
    await show(tester, on, reduced: true);
    expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).duration,
        Duration.zero);
  });

  testWidgets('the buttons stand in what is covered, not in what is free',
      (tester) async {
    await show(tester, on);
    final video = tester.getRect(find.byType(ClearAreaHint));
    final free = HudLayout.clearOfButtons(const Size(1080, 1920));
    for (final icon in find.byType(Icon).evaluate()) {
      final at = tester.getRect(find.byWidget(icon.widget));
      expect(at.left, greaterThanOrEqualTo(video.left + free.right / 6));
      expect(at.right, lessThanOrEqualTo(video.right));
      expect(at.bottom, lessThanOrEqualTo(video.top + free.bottom / 6));
    }
    expect(find.byType(Icon), findsNWidgets(4));
  });
}
