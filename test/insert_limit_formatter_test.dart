// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/insert_limit_formatter.dart';

/// [text] with the caret at [caret], and the word a keyboard is still
/// working on at [composing].
TextEditingValue _value(
  String text,
  int caret, {
  TextRange composing = TextRange.empty,
}) =>
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret),
      composing: composing,
    );

void main() {
  group('InsertLimitFormatter (#108)', () {
    const limit = InsertLimitFormatter(10);
    TextEditingValue fit(TextEditingValue old, TextEditingValue next) =>
        limit.formatEditUpdate(old, next);

    test('text within the limit passes as it is', () {
      final next = _value('0123456789', 10);
      expect(identical(fit(_value('012', 3), next), next), isTrue);
    });

    test('new text before the end is shortened, and the end stays', () {
      // "two " pasted in front of "Go.": three characters too many.
      final old = _value('Draw. Go.', 6);
      final next = _value('Draw. two Go.', 10);

      expect(fit(old, next), _value('Draw. tGo.', 7));
      // Flutter's own limit makes the room at the end of the text, which
      // is why this formatter goes before it.
      expect(
        LengthLimitingTextInputFormatter(
          10,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
        ).formatEditUpdate(old, next).text,
        'Draw. two ',
      );
    });

    test('a full text takes nothing more, wherever it is put', () {
      expect(
        fit(_value('0123456789', 3), _value('012x3456789', 4)),
        _value('0123456789', 3),
      );
      expect(
        fit(_value('0123456789', 0), _value('xyz0123456789', 3)),
        _value('0123456789', 0),
      );
      expect(
        fit(_value('0123456789', 10), _value('0123456789x', 11)),
        _value('0123456789', 10),
      );
    });

    test('a selection replaced by something longer gets what fits of it', () {
      const old = TextEditingValue(
        text: 'abcXYZdefg',
        selection: TextSelection(baseOffset: 3, extentOffset: 6),
      );

      expect(fit(old, _value('abc12345defg', 8)), _value('abc123defg', 6));
    });

    test('a character goes in whole or not at all', () {
      // A family of three and a thumb with a skin tone: one character
      // each to a reader, eight and four code units to Dart.
      final family = String.fromCharCodes(
        [0x1F468, 0x200D, 0x1F469, 0x200D, 0x1F467],
      );
      final thumb = String.fromCharCodes([0x1F44D, 0x1F3FD]);
      final old = _value('abcdefgh', 4);
      final next = _value('abcd$family${thumb}xefgh', 4 + 8 + 4 + 1);

      expect(fit(old, next), _value('abcd$family${thumb}efgh', 4 + 8 + 4));
      expect(
        const InsertLimitFormatter(9).formatEditUpdate(old, next),
        _value('abcd${family}efgh', 4 + 8),
      );
      expect(
        const InsertLimitFormatter(8).formatEditUpdate(old, next),
        _value('abcdefgh', 4),
      );
    });

    test('a word is cut while the keyboard is still working on it', () {
      // Swiped: "tw" grows to "twelve" in one step.
      expect(
        fit(
          _value('Draw. tw', 8, composing: const TextRange(start: 6, end: 8)),
          _value(
            'Draw. twelve',
            12,
            composing: const TextRange(start: 6, end: 12),
          ),
        ),
        _value('Draw. twel', 10, composing: const TextRange(start: 6, end: 10)),
      );
    });

    test('a letter put into a word of a full text leaves the word whole', () {
      // The keyboard works on "Draw" as a whole once the caret is in it.
      const working = TextRange(start: 4, end: 8);
      expect(
        fit(
          _value('Go. Draw 2', 6, composing: working),
          _value(
            'Go. Drxaw 2',
            7,
            composing: const TextRange(start: 4, end: 9),
          ),
        ),
        _value('Go. Draw 2', 6, composing: working),
      );
    });

    test('a change with no caret is shortened as well', () {
      expect(
        fit(
          const TextEditingValue(text: 'abcdefghi'),
          const TextEditingValue(text: 'abcXXdefghi'),
        ),
        const TextEditingValue(text: 'abcXdefghi'),
      );
    });

    group('where a composition may run over the limit', () {
      setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
      tearDown(() => debugDefaultTargetPlatformOverride = null);

      // Five letters on the way to one or two characters, as with pinyin.
      final composed = _value(
        'Draw. zhongGo.',
        11,
        composing: const TextRange(start: 6, end: 11),
      );

      test('it is left alone until it ends', () {
        expect(
          identical(fit(_value('Draw. Go.', 6), composed), composed),
          isTrue,
        );
      });

      test('what it ends as is shortened, and the end stays', () {
        expect(
          fit(composed, _value('Draw. QRGo.', 8)),
          _value('Draw. QGo.', 7),
        );
      });

      test('ended as it stands, it is shortened all the same', () {
        expect(
          fit(composed, _value('Draw. zhongGo.', 11)),
          _value('Draw. zGo.', 7),
        );
      });

      test('ended as something that fits, it is kept', () {
        final short = _value('Draw. QGo.', 7);
        expect(identical(fit(composed, short), short), isTrue);
      });
    });
  });
}
