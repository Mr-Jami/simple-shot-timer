// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math';

import 'package:characters/characters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/shared_name.dart';
import 'package:simple_shot_timer/models/shared_notes.dart';
import 'package:simple_shot_timer/models/shared_text.dart';

/// The character with the code point [rune]. Written by number, so that the
/// ones nobody can see can be read here.
String c(int rune) => String.fromCharCode(rune);

const _max = DrillPlaylist.maxNotesLength;

/// Man, joiner, woman, joiner, girl: one character to a reader.
final _family = [0x1F468, 0x200D, 0x1F469, 0x200D, 0x1F467].map(c).join();

final _target = c(0x1F3AF);
final _accent = c(0x0301);

void main() {
  group('notes that may travel (#108)', () {
    test('are lines of text with a line break between them', () {
      for (final notes in [
        'Steel at 7 m',
        'A',
        'Two targets at 7 m.\nDraw, two each, reload, two each.',
        'Setup\n\nThree targets, 1 m apart.',
        'Übung für Anfänger: 3 Scheiben, 10 m',
        'Мишени на 7 м\nДва выстрела',
        'Par 2.0s (dry) & more: 1/2, 50%!',
        'Fire $_target then move',
        // Joined emoji keep their joiner.
        'Team $_family',
        // Marks as writing uses them.
        'Vie${c(0x0302)}${_accent}t',
        // Text that looks like a placeholder is text.
        '{name} and {count}',
      ]) {
        expect(SharedNotes.isValid(notes), isTrue,
            reason: '${notes.runes.toList()}');
        expect(SharedNotes.clean(notes), notes);
      }
    });

    test('hold up to 500 characters as a reader counts them', () {
      expect(SharedNotes.isValid('a' * _max), isTrue);
      expect(SharedNotes.isValid('a' * (_max + 1)), isFalse);
      // A line break is a character.
      expect(SharedNotes.isValid('${'a' * 249}\n${'a' * 250}'), isTrue);
      expect(SharedNotes.isValid('${'a' * 250}\n${'a' * 250}'), isFalse);
      // A joined emoji is one, whatever it is made of.
      expect(SharedNotes.isValid(_family * _max), isTrue);
      expect(SharedNotes.isValid(_family * (_max + 1)), isFalse);
    });

    test('are refused when they are not written the one way', () {
      for (final notes in [
        '',
        ' ',
        '\n',
        // A space at an end of a line, or two in a row.
        'A ',
        ' A',
        'A  B',
        'A \nB',
        'A\n B',
        // An empty line at an end, or two in a row.
        'A\n',
        '\nA',
        'A\n\n\nB',
        // Every other way to end a line or to make a gap.
        'A\r\nB',
        'A\rB',
        'A\tB',
        'A${c(0x0B)}B',
        'A${c(0x0C)}B',
        'A${c(0x85)}B',
        'A${c(0x2028)}B',
        'A${c(0x2029)}B',
        'A${c(0xA0)}B',
        'A${c(0x3000)}B',
      ]) {
        expect(SharedNotes.isValid(notes), isFalse,
            reason: '${notes.runes.toList()}');
      }
    });

    test('are refused with anything in them a reader cannot see', () {
      for (final notes in [
        // Text direction: the line would read backwards from here on.
        'Safe ${c(0x202E)}gnp.exe',
        'A${c(0x2066)}B${c(0x2069)}',
        'A${c(0x200E)}B',
        'A${c(0x061C)}B',
        // Invisible.
        'A${c(0x200B)}B',
        'A${c(0x200C)}B',
        'A${c(0x2060)}B',
        'A${c(0xFEFF)}B',
        'A${c(0xAD)}B',
        'A${c(0)}B',
        // A joiner anywhere but between two emoji.
        'A${c(0x200D)}B',
        // Private use, a tag, a filler that shows nothing.
        'A${c(0xE000)}B',
        'A${c(0xE0041)}B',
        'A${c(0x3164)}B',
        // A letter under a pile of marks.
        'Z${_accent * 5}',
        // A line that shows nothing is an empty line in disguise: with it
        // a text could push what follows out of sight.
        'A\n${c(0xFE0F)}\nB',
        'A\n$_accent\nB',
        'A\n${c(0x2800)}\nB',
      ]) {
        expect(SharedNotes.isValid(notes), isFalse,
            reason: '${notes.runes.toList()}');
      }
    });
  });

  group('cleaning notes for the way', () {
    test('keeps the lines and tidies each one like a name', () {
      expect(
        SharedNotes.clean('  Setup:   two targets \r\n\tDraw,  fire  '),
        'Setup: two targets\nDraw, fire',
      );
      // Spaces of other kinds are the space they stood for.
      expect(SharedNotes.clean('7${c(0xA0)}m${c(0x3000)}away'), '7 m away');
    });

    test('takes every kind of line end for a line break', () {
      for (final end in [
        '\n',
        '\r\n',
        '\r',
        c(0x0B),
        c(0x0C),
        c(0x85),
        c(0x2028),
        c(0x2029),
      ]) {
        expect(SharedNotes.clean('A${end}B'), 'A\nB',
            reason: '${end.runes.toList()}');
      }
    });

    test('leaves one empty line where there were several, none at the ends',
        () {
      expect(SharedNotes.clean('\n\nA\n\n\n\nB\n \n'), 'A\n\nB');
      // Lines that show nothing are empty lines, and do not keep two of
      // them apart.
      expect(
        SharedNotes.clean('A\n\n${c(0x200B)}\n${c(0xFE0F)}\n\nB'),
        'A\n\nB',
      );
    });

    test('drops what cannot be seen and keeps the rest', () {
      expect(
        SharedNotes.clean('Sa${c(0x200B)}fe ${c(0x202E)}txt'),
        'Safe txt',
      );
      expect(SharedNotes.clean('Z${_accent * 12}'), 'Z${_accent * 4}');
      expect(SharedNotes.clean('A${c(0x200D)}B $_family'), 'AB $_family');
    });

    test('cuts at 500 characters and tidies the end again', () {
      expect(SharedNotes.clean('a' * 600), 'a' * _max);
      expect(SharedNotes.clean(_family * 600), _family * _max);
      // The cut falls behind a space, a line break, an empty line.
      expect(SharedNotes.clean('${'a' * 499} bbb'), 'a' * 499);
      expect(SharedNotes.clean('${'a' * 499}\nbbb'), 'a' * 499);
      expect(SharedNotes.clean('${'a' * 498}\n\nbbb'), 'a' * 498);
      // Or between a joiner and what it joined: the joiner goes too.
      final arrow = c(0x2190);
      expect(
        SharedNotes.clean('${'a' * 499}$arrow${c(0x200D)}$arrow'),
        '${'a' * 499}$arrow',
      );
    });

    test('nothing left is no notes', () {
      for (final raw in [
        '',
        '   ',
        '\n\n',
        ' \r\n\t',
        c(0x200B),
        '$_accent\n${c(0xFE0F)}',
      ]) {
        expect(SharedNotes.clean(raw), '', reason: '${raw.runes.toList()}');
      }
    });

    test(
        'whatever goes in, what comes out may travel, and cleaning it '
        'again changes nothing', () {
      final random = Random(108);
      // What notes are made of, and what must not be in them.
      const pool = [
        0x41, 0x61, 0x20, 0x20, 0x0A, 0x0A, 0x0D, 0x09, 0xE4, 0x416, //
        0x0301, 0x0301, 0x200D, 0x200B, 0x202E, 0xFE0F, 0x1F3AF, 0x1F468,
        0x2190, 0xA0, 0x2028, 0x3000, 0x2800, 0xE000, 0x00, 0x7F,
      ];
      void feed(String raw) {
        final cleaned = SharedNotes.clean(raw);
        expect(
          cleaned.isEmpty || SharedNotes.isValid(cleaned),
          isTrue,
          reason: '${raw.runes.toList()}',
        );
        expect(SharedNotes.clean(cleaned), cleaned);
        expect(cleaned.characters.length, lessThanOrEqualTo(_max));
      }

      for (var i = 0; i < 3000; i++) {
        feed(String.fromCharCodes([
          for (var n = random.nextInt(700); n > 0; n--)
            pool[random.nextInt(pool.length)],
        ]));
        // Any characters at all, halves of pairs and NUL included.
        feed(String.fromCharCodes([
          for (var n = random.nextInt(80); n > 0; n--) random.nextInt(0x10000),
        ]));
      }
    });
  });

  group('names and notes share their rules', () {
    test('a line of notes is refused for what a name is refused for', () {
      for (final line in [
        'Bill Drill',
        'Bill  Drill',
        ' Bill',
        'Bill${c(0x200B)}Drill',
        'Safe ${c(0x202E)}gnp.exe',
        'Z${_accent * 5}',
        c(0xFE0F),
        'Team $_family',
      ]) {
        expect(SharedText.isValid(line), SharedName.isValid(line),
            reason: '${line.runes.toList()}');
        expect(SharedNotes.isValid(line), SharedName.isValid(line),
            reason: '${line.runes.toList()}');
      }
    });

    test('a name is one line, and shorter', () {
      final long = 'a' * (CustomDrill.maxNameLength + 1);
      expect(SharedText.isValid(long), isTrue);
      expect(SharedNotes.isValid(long), isTrue);
      expect(SharedName.isValid(long), isFalse);
      expect(SharedName.clean(long), 'a' * CustomDrill.maxNameLength);
      // A line break in a name is the space it stood for.
      expect(SharedName.clean('Bill\nDrill'), 'Bill Drill');
      expect(SharedNotes.clean('Bill\nDrill'), 'Bill\nDrill');
      // The cut can end on a space.
      expect(
        SharedName.clean('${'a' * (CustomDrill.maxNameLength - 1)} b'),
        'a' * (CustomDrill.maxNameLength - 1),
      );
    });
  });
}
