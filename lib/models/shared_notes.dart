// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:characters/characters.dart';

import 'drill_playlist.dart';
import 'shared_text.dart';

/// The rules for a playlist's notes that travel in a shared code (issue
/// #108). Like a shared name they come from a stranger, and they are shown
/// in the preview and on the playlist's page.
///
/// Notes are lines of [SharedText] with a line break between them. Each
/// line is written as a name would be (single spaces, none at either end),
/// at most one empty line stands between two lines, none at either end, and
/// the whole has at most [DrillPlaylist.maxNotesLength] characters as a
/// reader counts them, line breaks among them. So a text cannot hide behind
/// a run of blank lines, or under characters that show nothing.
///
/// The side that shares makes notes fit with [clean]; the side that imports
/// takes them only if [isValid] and never repairs them. On the phone they
/// were written on, notes stay as they were typed
/// ([DrillPlaylist.normalizeNotes]).
abstract final class SharedNotes {
  /// Whether [notes] may travel as they are. Empty notes are none, and
  /// never valid: a playlist without notes has nothing to say about them.
  static bool isValid(String notes) {
    if (notes.characters.length > DrillPlaylist.maxNotesLength) return false;
    // An empty line may only follow a line that shows something.
    var afterText = false;
    for (final line in notes.split('\n')) {
      if (line.isEmpty) {
        if (!afterText) return false;
        afterText = false;
      } else {
        if (!SharedText.isValid(line)) return false;
        afterText = true;
      }
    }
    // An empty text, or an empty last line.
    return afterText;
  }

  /// [raw] with everything [isValid] refuses taken out and cut to the
  /// longest length it allows. The result is valid, or empty when nothing
  /// of the notes is left.
  static String clean(String raw) {
    var notes = _tidy(raw);
    if (notes.characters.length > DrillPlaylist.maxNotesLength) {
      // Once more: the cut can end on a space, an empty line or half of a
      // joined emoji.
      notes = _tidy(
        notes.characters.take(DrillPlaylist.maxNotesLength).toString(),
      );
    }
    return isValid(notes) ? notes : '';
  }

  /// Every line of [raw] cleaned by itself, with one empty line where
  /// there were several and none at either end. A line that shows nothing
  /// counts as empty.
  static String _tidy(String raw) {
    final lines = <String>[];
    for (final line in raw.split(_lineEnd)) {
      final cleaned = SharedText.clean(line);
      if (cleaned.isNotEmpty) {
        lines.add(cleaned);
      } else if (lines.isNotEmpty && lines.last.isNotEmpty) {
        lines.add('');
      }
    }
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    return lines.join('\n');
  }

  /// Everything that ends a line: the line break, and what keyboards and
  /// other systems write for one (carriage return with or without a line
  /// feed, vertical tab, form feed, next line, and the line and paragraph
  /// separators).
  static final RegExp _lineEnd = RegExp(r'\r\n|[\n\x0B\x0C\r\x85\u2028\u2029]');
}
