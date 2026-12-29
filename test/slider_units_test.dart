// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/slider_units.dart';

/// As `context.secondsUnit()` and its like make them in English; which unit
/// a language gets is units_test's subject.
const secondsFromMsUnit =
    ScaledIntUnit(divisor: 1000, decimals: 1, suffix: 's');
const wholeSecondsFromMsUnit = ScaledIntUnit(divisor: 1000, suffix: 's');
const millisecondsUnit = ScaledIntUnit(suffix: 'ms');
const hertzUnit = HertzUnit(suffix: ' Hz', kiloSuffix: ' kHz');

void main() {
  group('SecondsFromMsUnit', () {
    test('formats ms as one-decimal seconds', () {
      expect(secondsFromMsUnit.format(2500), '2.5s');
      expect(secondsFromMsUnit.format(0), '0.0s');
    });

    test('edit round-trip', () {
      expect(secondsFromMsUnit.editText(2500), '2.5');
      expect(secondsFromMsUnit.parse('2.5'), 2500);
      expect(secondsFromMsUnit.parse(secondsFromMsUnit.editText(1234)), 1200);
    });

    test('accepts comma decimals and a typed suffix', () {
      expect(secondsFromMsUnit.parse('2,5'), 2500);
      expect(secondsFromMsUnit.parse(' 2.5s '), 2500);
      expect(secondsFromMsUnit.parse('2,5 S'), 2500);
    });

    test('rejects garbage', () {
      expect(secondsFromMsUnit.parse(''), isNull);
      expect(secondsFromMsUnit.parse('abc'), isNull);
      expect(secondsFromMsUnit.parse('2..5'), isNull);
    });

    test('rejects Infinity and NaN', () {
      expect(secondsFromMsUnit.parse('Infinity'), isNull);
      expect(secondsFromMsUnit.parse('-Infinity'), isNull);
      expect(secondsFromMsUnit.parse('NaN'), isNull);
      expect(fractionPercentUnit.parse('Infinity'), isNull);
      expect(hertzUnit.parse('NaN'), isNull);
    });

    test('a number of any length is a number, for its range to judge', () {
      // 306 digits are read as a finite number, and are none any more once
      // multiplied into milliseconds.
      for (final digits in [20, 100, 306, 308]) {
        expect(secondsFromMsUnit.parse('9' * digits), greaterThan(30000));
        expect(secondsFromMsUnit.parse('-${'9' * digits}'), lessThan(0));
      }
      expect(secondsFromMsUnit.parse('1e306'), greaterThan(30000));
      expect(millisecondsUnit.parse('9' * 308), greaterThan(500));
      expect(hertzUnit.parse('9' * 308), greaterThan(8000));
    });

    test('range hint carries the unit', () {
      expect(secondsFromMsUnit.rangeHint(100, 30000), '0.1s – 30.0s');
    });
  });

  group('WholeSecondsFromMsUnit', () {
    test('formats and parses whole seconds', () {
      expect(wholeSecondsFromMsUnit.format(60000), '60s');
      expect(wholeSecondsFromMsUnit.parse('90'), 90000);
      expect(wholeSecondsFromMsUnit.parse('90.5'), 90500);
    });
  });

  group('MillisecondsUnit', () {
    test('formats and parses plain ms', () {
      expect(millisecondsUnit.format(80), '80ms');
      expect(millisecondsUnit.parse('80'), 80);
      expect(millisecondsUnit.parse('80ms'), 80);
      expect(millisecondsUnit.parse('80.4'), 80);
    });
  });

  group('HertzUnit', () {
    test('row display compacts to kHz above 1000', () {
      expect(hertzUnit.format(300), '300 Hz');
      expect(hertzUnit.format(6000), '6.0 kHz');
    });

    test('edit text and parse stay in plain Hz', () {
      expect(hertzUnit.editText(6000), '6000');
      expect(hertzUnit.parse('6000'), 6000);
      expect(hertzUnit.parse('6000 Hz'), 6000);
    });

    test('range hint uses plain Hz', () {
      expect(hertzUnit.rangeHint(50, 2000), '50 Hz – 2000 Hz');
    });
  });

  group('PercentUnit', () {
    test('formats and parses', () {
      expect(percentUnit.format(15), '15%');
      expect(percentUnit.parse('15'), 15);
      expect(percentUnit.parse('15%'), 15);
    });
  });

  group('FractionPercentUnit', () {
    test('displays a 0..1 fraction as percent', () {
      expect(fractionPercentUnit.format(0.9), '90%');
      expect(fractionPercentUnit.editText(0.9), '90');
    });

    test('parses percent back to a fraction', () {
      expect(fractionPercentUnit.parse('90'), closeTo(0.9, 1e-9));
      expect(fractionPercentUnit.parse('90%'), closeTo(0.9, 1e-9));
    });
  });

  group('CountUnit', () {
    test('plain integer round-trip', () {
      expect(countUnit.format(500), '500');
      expect(countUnit.parse('500'), 500);
      expect(countUnit.parse('bogus'), isNull);
    });
  });
}
