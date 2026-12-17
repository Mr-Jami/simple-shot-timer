// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:characters/characters.dart';

import 'custom_drill.dart';

/// The rules for a drill or playlist name that travels in a shared code
/// (issue #92). Such a name comes from a stranger and is shown in the
/// preview, the Drills tab, the Timer chip, snackbars and dialogs, so it
/// may hold only what a reader can see.
///
/// The side that shares makes a name fit with [clean]; the side that
/// imports takes a name only if [isValid] and never repairs one.
abstract final class SharedName {
  /// Most code points in one character as a reader counts them. Real text
  /// stays far below it (the longest joined emoji have eight); a letter
  /// under a pile of combining marks does not.
  static const int maxCodePointsPerCharacter = 10;

  /// Most combining marks in a row. Writing systems stack two or three; a
  /// pile of them (the "zalgo" text that runs over its neighbours) has no
  /// meaning.
  static const int maxMarksInARow = 4;

  static const int _joiner = 0x200D;
  static const int _emojiStyle = 0xFE0F;

  /// Whether [name] may travel as it is: it shows something, is written as
  /// the name dialog would store it, has at most
  /// [CustomDrill.maxNameLength] characters as a reader counts them, and
  /// nothing in it that is invisible, steers the text direction or has no
  /// agreed meaning.
  static bool isValid(String name) {
    if (CustomDrill.normalizeName(name) != name) return false;
    final runes = name.runes.toList();
    if (!_showsSomething(runes)) return false;
    var marks = 0;
    for (var i = 0; i < runes.length; i++) {
      if (_refused(runes[i])) return false;
      if (runes[i] == _joiner && !_joinsEmoji(runes, i)) return false;
      marks = _mark(runes[i]) ? marks + 1 : 0;
      if (marks > maxMarksInARow) return false;
    }
    var length = 0;
    for (final character in name.characters) {
      if (++length > CustomDrill.maxNameLength) return false;
      if (character.runes.length > maxCodePointsPerCharacter) return false;
    }
    return true;
  }

  /// [raw] with everything [isValid] refuses taken out and cut to the
  /// longest length it allows. The result is valid, or empty when nothing
  /// of the name is left.
  static String clean(String raw) {
    // Spaces first: a tab or a line break becomes the space it stood for
    // and is not dropped like the other control characters.
    final allowed = [
      for (final rune in CustomDrill.normalizeName(raw).runes)
        if (!_refused(rune)) rune,
    ];
    final joined = <int>[];
    var marks = 0;
    for (var i = 0; i < allowed.length; i++) {
      final rune = allowed[i];
      if (rune == _joiner && !_joinsEmoji(allowed, i)) continue;
      marks = _mark(rune) ? marks + 1 : 0;
      if (marks <= maxMarksInARow) joined.add(rune);
    }
    final text = StringBuffer();
    for (final character in String.fromCharCodes(joined).characters) {
      // A character with too much stacked on it keeps its base alone.
      text.write(
        character.runes.length > maxCodePointsPerCharacter
            ? String.fromCharCode(character.runes.first)
            : character,
      );
    }
    final cut = CustomDrill.normalizeName(text.toString())
        .characters
        .take(CustomDrill.maxNameLength)
        .toString();
    // The cut can end on a space.
    final name = CustomDrill.normalizeName(cut);
    return _showsSomething(name.runes) ? name : '';
  }

  /// Whether there is a character in [runes] that stands by itself: not
  /// all of them are marks on, or changes to, a character that is not there.
  static bool _showsSomething(Iterable<int> runes) => runes.any(
        (rune) =>
            rune != 0x20 &&
            !_mark(rune) &&
            rune != _emojiStyle &&
            rune != _joiner,
      );

  /// The combining marks that go on any letter (accents, enclosing circles,
  /// half marks): the ones a pile is made of.
  static bool _mark(int rune) =>
      (rune >= 0x0300 && rune <= 0x036F) ||
      (rune >= 0x0483 && rune <= 0x0489) ||
      (rune >= 0x1AB0 && rune <= 0x1AFF) ||
      (rune >= 0x1DC0 && rune <= 0x1DFF) ||
      (rune >= 0x20D0 && rune <= 0x20FF) ||
      (rune >= 0xFE20 && rune <= 0xFE2F);

  /// Whether the joiner at [index] holds two emoji together, as in a family
  /// or a flag with a symbol on it. Anywhere else it is an invisible
  /// character like the others.
  static bool _joinsEmoji(List<int> runes, int index) {
    var before = index - 1;
    while (before >= 0 && runes[before] == _emojiStyle) {
      before--;
    }
    return before >= 0 &&
        _pictograph(runes[before]) &&
        index + 1 < runes.length &&
        _pictograph(runes[index + 1]);
  }

  /// The blocks the joined emoji are made of: arrows, the two symbol
  /// blocks, stars and squares, and the emoji planes.
  static bool _pictograph(int rune) =>
      (rune >= 0x2190 && rune <= 0x21FF) ||
      (rune >= 0x2600 && rune <= 0x27BF) ||
      (rune >= 0x2B00 && rune <= 0x2BFF) ||
      (rune >= 0x1F000 && rune <= 0x1FAFF);

  static bool _refused(int rune) {
    for (var i = 0; i < _refusedRanges.length; i += 2) {
      if (rune >= _refusedRanges[i] && rune <= _refusedRanges[i + 1]) {
        return true;
      }
    }
    // The last two code points of every plane mean nothing.
    return (rune & 0xFFFE) == 0xFFFE;
  }

  /// First and last code point of each refused range. The joiner U+200D is
  /// not in here: [_joinsEmoji] decides about it.
  static const List<int> _refusedRanges = [
    0x0000, 0x001F, // control characters: NUL, tab, line breaks
    0x007F, 0x009F, // DEL and the second set of control characters
    0x00AD, 0x00AD, // soft hyphen
    0x034F, 0x034F, // combining grapheme joiner
    0x061C, 0x061C, // Arabic letter mark (text direction)
    0x115F, 0x1160, // Hangul fillers: letters that show nothing
    0x17B4, 0x17B5, // Khmer vowels that show nothing
    0x180B, 0x180F, // Mongolian format characters
    0x200B, 0x200C, // zero width space and non-joiner
    0x200E, 0x200F, // left-to-right and right-to-left mark
    0x202A, 0x202E, // text direction embeddings and overrides
    0x2060, 0x206F, // word joiner, invisible operators, direction isolates
    0x2800, 0x2800, // the braille pattern without a dot: a blank
    0x3164, 0x3164, // Hangul filler
    0xD800, 0xDFFF, // half of a pair: not a character by itself
    0xE000, 0xF8FF, // private use
    0xFDD0, 0xFDEF, // not characters
    0xFE00, 0xFE0E, // variation selectors, but for the one that asks for emoji
    0xFEFF, 0xFEFF, // zero width no-break space
    0xFFA0, 0xFFA0, // halfwidth Hangul filler
    0xFFF0, 0xFFFC, // interlinear marks and the object placeholder
    0x1BCA0, 0x1BCA3, // shorthand format characters
    0x1D173, 0x1D17A, // musical format characters
    0xE0000, 0xE007F, // tag characters
    0xE0100, 0xE01EF, // more variation selectors
    0xF0000, 0x10FFFF, // private use planes
  ];
}
