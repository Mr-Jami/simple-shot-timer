// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/slider_units.dart';
import 'package:simple_shot_timer/widgets/settings_slider.dart';

/// The end of a change, as [SettingsIntSlider] tells it (issue #123).
void main() {
  Future<void> pump(
    WidgetTester tester, {
    int? magnet,
    ValueChanged<int>? onChangeEnd,
  }) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SettingsIntSlider(
            label: 'Duration',
            value: 2000,
            min: 500,
            max: 30000,
            step: 100,
            unit: countUnit,
            magnet: magnet,
            onChanged: (_) {},
            onChangeEnd: onChangeEnd,
          ),
        ),
      ));

  Slider slider(WidgetTester tester) => tester.widget(find.byType(Slider));

  testWidgets('the value a change ends on is the one the slider settles on',
      (tester) async {
    final ended = <int>[];
    await pump(tester, magnet: 500, onChangeEnd: ended.add);

    // In steps, and pulled onto the half second next to it like every
    // value on the way.
    slider(tester).onChangeEnd!(2380);
    slider(tester).onChangeEnd!(2240);
    // Never outside the range.
    slider(tester).onChangeEnd!(99999);

    expect(ended, [2500, 2200, 30000]);
  });

  testWidgets('without a magnet it is the nearest step', (tester) async {
    final ended = <int>[];
    await pump(tester, onChangeEnd: ended.add);

    slider(tester).onChangeEnd!(2380);

    expect(ended, [2400]);
  });

  testWidgets('a slider nobody asks about its end tells none', (tester) async {
    await pump(tester);

    expect(slider(tester).onChangeEnd, isNull);
  });
}
