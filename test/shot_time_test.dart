// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/shot_time.dart';
import 'package:simple_shot_timer/utils/slider_units.dart';

/// Issues #114 and #130: which typed text is the time of a shot.
void main() {
  test('a time is read with a point or a comma', () {
    expect(parseShotTimeMs('1.25'), 1250);
    expect(parseShotTimeMs('1,25'), 1250);
    expect(parseShotTimeMs('12'), 12000);
    expect(parseShotTimeMs(',5'), 500);
    expect(parseShotTimeMs(' 1.25 '), 1250);
  });

  test('the unit that is shown may be typed too', () {
    const unit = ScaledIntUnit(divisor: 1000, decimals: 2, suffix: 's');
    expect(parseShotTimeMs('1.25s', unit: unit), 1250);
    expect(parseShotTimeMs('1,25 s', unit: unit), 1250);
    expect(parseShotTimeMs('1000s', unit: unit), isNull);
    expect(parseShotTimeMs('1.25x', unit: unit), isNull);
  });

  test('a time is kept in whole milliseconds', () {
    expect(parseShotTimeMs('1.2345'), 1235);
    expect(parseShotTimeMs('0.285'), 285);
  });

  test('the range runs from 0 to 999.99 s, both included', () {
    expect(parseShotTimeMs('0'), 0);
    expect(parseShotTimeMs('0,00'), 0);
    expect(parseShotTimeMs('999.99'), maxShotTimeMs);
    expect(parseShotTimeMs('999,99'), 999990);
    expect(parseShotTimeMs('1000'), isNull);
    expect(parseShotTimeMs('999.995'), isNull);
    expect(parseShotTimeMs('-0.01'), isNull);
    expect(parseShotTimeMs('-5'), isNull);
  });

  test('the numbers of issue #114 are no time', () {
    expect(parseShotTimeMs('999999999999999999999999'), isNull);
    expect(parseShotTimeMs('1000000'), isNull);
    expect(parseShotTimeMs('9' * 400), isNull);
    // Still a number as it is read, and too large for one in milliseconds.
    expect(parseShotTimeMs('9' * 306), isNull);
    expect(parseShotTimeMs('9' * 308), isNull);
    expect(parseShotTimeMs('1e306'), isNull);
    expect(parseShotTimeMs('-1e306'), isNull);
    expect(parseShotTimeMs('Infinity'), isNull);
    expect(parseShotTimeMs('-Infinity'), isNull);
    expect(parseShotTimeMs('NaN'), isNull);
  });

  test('text that is no number is no time', () {
    expect(parseShotTimeMs(''), isNull);
    expect(parseShotTimeMs(' '), isNull);
    expect(parseShotTimeMs('abc'), isNull);
    expect(parseShotTimeMs('1.2.3'), isNull);
    expect(parseShotTimeMs('1,2,3'), isNull);
    expect(parseShotTimeMs('.'), isNull);
    expect(parseShotTimeMs('-'), isNull);
  });

  test('a time is shown with two decimals', () {
    expect(shotTimeUnit.editText(1700), '1.70');
  });
}
