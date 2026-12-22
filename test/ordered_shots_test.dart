// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/shot.dart';

/// The order a string keeps its shots in, whoever adds one or changes a
/// time (issue #118): the Timer after a run, and Review.
void main() {
  Shot shot(int ms, {int cycle = 1, int? id, int index = 0}) =>
      Shot(id: id, index: index, timeMs: ms, cycleIndex: cycle);

  test('by cycle, then by time, each with its place as index', () {
    final ordered = orderedShots([
      shot(900, cycle: 2, index: 7),
      shot(3000, index: 7),
      shot(1000, index: 7),
      shot(400, cycle: 2, index: 7),
      shot(2000, index: 7),
    ]);

    expect(
      [for (final s in ordered) (s.cycleIndex, s.timeMs)],
      [(1, 1000), (1, 2000), (1, 3000), (2, 400), (2, 900)],
    );
    expect([for (final s in ordered) s.index], [0, 1, 2, 3, 4]);
  });

  test('a later cycle stays behind an earlier one, whatever the times', () {
    final ordered = orderedShots([shot(100, cycle: 2), shot(5000)]);

    expect([for (final s in ordered) s.cycleIndex], [1, 2]);
  });

  test('shots of one time stay as they stood', () {
    // Enough of them for a sort that is free to swap equals to do so.
    final shots = [
      for (var i = 0; i < 200; i++) shot((i % 3) * 100, id: i),
    ];

    final ordered = orderedShots(shots);

    for (final ms in [0, 100, 200]) {
      final ids = [
        for (final s in ordered)
          if (s.timeMs == ms) s.id!,
      ];
      expect(ids, [...ids]..sort(), reason: 'the shots at $ms ms');
    }
    expect(
        [for (final s in ordered) s.index], [for (var i = 0; i < 200; i++) i]);
  });

  test('the list given is left as it is', () {
    final shots = [shot(2000, index: 0), shot(1000, index: 1)];

    final ordered = orderedShots(shots);

    expect([for (final s in shots) s.timeMs], [2000, 1000]);
    expect([for (final s in shots) s.index], [0, 1]);
    expect([for (final s in ordered) s.timeMs], [1000, 2000]);
  });

  test('no shots give no shots', () {
    expect(orderedShots(const []), isEmpty);
  });
}
