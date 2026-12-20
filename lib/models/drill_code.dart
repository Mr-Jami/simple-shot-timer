// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';

import 'app_settings.dart';
import 'drill_config.dart';
import 'drill_playlist.dart';
import 'enums.dart';
import 'shared_item.dart';
import 'shared_name.dart';
import 'shared_notes.dart';

/// What [DrillCode.decode] made of a text.
sealed class DrillCodeResult {
  const DrillCodeResult();
}

final class DrillCodeValid extends DrillCodeResult {
  const DrillCodeValid(this.item);

  final SharedItem item;
}

/// Not a drill code: damaged, cut off, mistyped or made up.
final class DrillCodeInvalid extends DrillCodeResult {
  const DrillCodeInvalid();
}

/// Written by a newer version of the app, in a format this one cannot
/// read. Nothing of it is guessed at.
final class DrillCodeNewer extends DrillCodeResult {
  const DrillCodeNewer();
}

/// The text form of a drill or a playlist that people pass on in a link, a
/// QR code or by hand (issue #92). Like a FEN string in chess, the code is
/// the drill: nothing is stored or looked up anywhere.
///
/// ```
/// 1.P2000x4i4000.R1000-4000.Bill_Drill.7QK2
/// | |            |          |          check characters
/// | |            |          name
/// | |            start delay: I instant | F2000 fixed 2 s
/// | |                         | R1000-4000 random 1 to 4 s
/// | drill: S standard | P2000 par 2 s | P2000x4i4000 par 2 s, 4 times,
/// |        4 s rest | T60000 stage 60 s
/// format version
///
/// 1.L.A30.Morning_routine~P2000.I.Draw~T60000.F2000.El_Prez.9XD4
///     A30 auto-play with a 30 s break | M30 move on by hand
///
/// 2.L.A30.Morning_routine.U3RlZWwgYXQgN20~P2000.I.Draw.T5DH
///                         the playlist's notes (issue #108)
/// ```
///
/// All times are milliseconds, the break is seconds. A name of letters,
/// digits and single spaces is written as it is with `_` for the space; any
/// other name is the base64url text of its UTF-8 bytes behind a `-`. Notes
/// are always that base64url text, with nothing in front.
///
/// Version 2 is version 1 with the notes field, and is written only for a
/// playlist that has notes. Every drill, and a playlist without notes, is
/// written as version 1, which the first app that could share (2.6.0) reads
/// too.
///
/// The rules that keep the format safe to take from a stranger:
///
/// * A code holds only what defines the drill. No ids, no dates, no
///   sensitivity, no other setting.
/// * It can say only what the app's own screens can make ([spec]). Anything
///   else makes the whole code invalid: nothing is pulled into range and
///   nothing is filled in.
/// * Every drill has one spelling. [decode] writes what it read again and
///   takes the code only if that gives the same text.
/// * Its characters are `A-Z a-z 0-9 - _ . ~`, which a link carries as they
///   are, and it ends in letters and digits, so no chat app leaves the last
///   character out of the link.
/// * The four check characters catch a code that was cut off or mistyped.
///   They prove nothing about who wrote it: anyone can write a valid code,
///   which is why every code is shown before anything is saved.
///
/// A change to the format gets a new version number. A newer code is then
/// refused by this version with [DrillCodeNewer], never half understood.
abstract final class DrillCode {
  static const int _firstVersion = 1;
  static const int _notesVersion = 2;

  /// The newest format this app reads. It writes the oldest one that can
  /// say what is shared: [_notesVersion] for a playlist with notes,
  /// [_firstVersion] for everything else.
  static const int version = _notesVersion;

  /// Longer texts are refused unread. A playlist of twenty drills with
  /// plain names and full notes in Latin letters stays below it, and a link
  /// of this length still fits a QR code.
  ///
  /// It was 2000 before notes (issue #108). The app of that time (2.6.0)
  /// takes a longer code for a damaged one, whatever its version.
  static const int maxLength = 2900;

  static const DrillCodeResult _invalid = DrillCodeInvalid();

  /// The code of [drill], or null when it cannot be shared: a name with
  /// nothing left to show, or a value the settings could not have made.
  static String? encodeDrill(SharedDrill drill) {
    final body = _drillBody(drill);
    return body == null ? null : _finish('$_firstVersion.$body');
  }

  /// The code of [playlist], or null when it cannot be shared: no drill to
  /// run, a drill that itself cannot be shared, notes that are not fit to
  /// travel, or too long a text.
  static String? encodePlaylist(SharedPlaylist playlist) {
    final name = _nameField(playlist.name);
    // Null for a playlist without notes, which has no such field.
    final notes = playlist.notes.isEmpty ? null : _notesField(playlist.notes);
    if (playlist.notes.isNotEmpty && notes == null) return null;
    final drills = playlist.drills;
    if (name == null ||
        drills.isEmpty ||
        drills.length > DrillPlaylist.maxDrills ||
        playlist.breakSeconds < 0 ||
        playlist.breakSeconds > DrillPlaylist.maxBreakSeconds) {
      return null;
    }
    final text =
        StringBuffer('${notes == null ? _firstVersion : _notesVersion}.L.')
          ..write(playlist.autoPlay ? 'A' : 'M')
          ..write(playlist.breakSeconds)
          ..write('.$name');
    if (notes != null) text.write('.$notes');
    for (final drill in drills) {
      // What the playlist page offers to add: a drill with a last beep.
      final body = drill.config.hasLastBeep ? _drillBody(drill) : null;
      if (body == null) return null;
      text.write('~$body');
    }
    return _finish(text.toString());
  }

  /// The code of [item], whichever kind it is.
  static String? encode(SharedItem item) => switch (item) {
        SharedDrill() => encodeDrill(item),
        SharedPlaylist() => encodePlaylist(item),
      };

  /// How a code writes what [config] runs, without a name, such as
  /// `P2000x4i4000.R1000-4000`. Two drills with the same text run the same,
  /// whatever they store in the fields their mode does not use. Null for a
  /// drill outside what the settings can make.
  static String? spec(DrillConfig config) {
    final drill = _modePart(config);
    final delay = _delayPart(config);
    return drill == null || delay == null ? null : '$drill.$delay';
  }

  /// Reads [code]. Never throws, whatever the text is.
  ///
  /// The drills in the result run with [sensitivityPercent], the
  /// sensitivity in use on this phone: a code has none.
  static DrillCodeResult decode(
    String code, {
    required int sensitivityPercent,
  }) {
    if (code.isEmpty || code.length > maxLength) return _invalid;
    for (var i = 0; i < code.length; i++) {
      if (!_inAlphabet(code[i])) return _invalid;
    }
    final reader = _Reader(code);
    final written = reader.number(maxDigits: 3);
    if (written == null || written == 0 || !reader.take('.')) return _invalid;
    if (written > version) return const DrillCodeNewer();

    // "." and the four check characters end the code.
    final end = code.length - _checkLength - 1;
    if (end <= reader.position || code[end] != '.') return _invalid;
    final payload = code.substring(0, end);
    if (_check(payload) != code.substring(end + 1)) return _invalid;

    final body = _Reader(payload, reader.position);
    final item = body.at('L')
        ? _readPlaylist(
            body,
            sensitivityPercent,
            withNotes: written >= _notesVersion,
          )
        : _readDrill(body, sensitivityPercent);
    if (item == null || !body.atEnd) return _invalid;
    // One spelling per drill. This is also what holds every number to its
    // range: a value the settings could not have made has no code at all.
    // And it holds every code to its version: a drill, or a playlist
    // without notes, that calls itself version 2 is not written that way.
    if (encode(item) != code) return _invalid;
    return DrillCodeValid(item);
  }

  // ---- Writing ----

  static String? _finish(String payload) {
    final code = '$payload.${_check(payload)}';
    return code.length > maxLength ? null : code;
  }

  static String? _drillBody(SharedDrill drill) {
    final timing = spec(drill.config);
    final name = _nameField(drill.name);
    return timing == null || name == null ? null : '$timing.$name';
  }

  static String? _modePart(DrillConfig c) {
    const step = AppSettings.durationStepMs;
    switch (c.drillMode) {
      case DrillMode.standard:
        return 'S';
      case DrillMode.par:
        if (!_onScale(
          c.parDurationMs,
          AppSettings.parDurationMinMs,
          AppSettings.parDurationMaxMs,
          step,
        )) {
          return null;
        }
        // A single par has no rest, whatever its slider was left on.
        if (c.parRepeatCount == 1) return 'P${c.parDurationMs}';
        if (c.parRepeatCount < 2 ||
            c.parRepeatCount > AppSettings.parRepeatMax ||
            !_onScale(c.parIntervalMs, 0, AppSettings.parIntervalMaxMs, step)) {
          return null;
        }
        return 'P${c.parDurationMs}x${c.parRepeatCount}i${c.parIntervalMs}';
      case DrillMode.stage:
        return _onScale(
          c.stageDurationMs,
          AppSettings.stageDurationMinMs,
          AppSettings.stageDurationMaxMs,
          AppSettings.stageDurationStepMs,
        )
            ? 'T${c.stageDurationMs}'
            : null;
    }
  }

  static String? _delayPart(DrillConfig c) {
    bool delay(int ms) =>
        _onScale(ms, 0, AppSettings.delayMaxMs, AppSettings.durationStepMs);
    switch (c.delayMode) {
      case DelayMode.instant:
        return 'I';
      case DelayMode.fixed:
        return delay(c.fixedDelayMs) ? 'F${c.fixedDelayMs}' : null;
      case DelayMode.random:
        return delay(c.randomDelayMinMs) &&
                delay(c.randomDelayMaxMs) &&
                c.randomDelayMinMs <= c.randomDelayMaxMs
            ? 'R${c.randomDelayMinMs}-${c.randomDelayMaxMs}'
            : null;
    }
  }

  /// Whether a slider from [min] to [max] in steps of [step] can show
  /// [value].
  static bool _onScale(int value, int min, int max, int step) =>
      value >= min && value <= max && value % step == 0;

  static String? _nameField(String name) {
    if (!SharedName.isValid(name)) return null;
    if (_isPlain(name)) return name.replaceAll(' ', '_');
    return '-${_packed(name)}';
  }

  /// The field for [notes], or null if they may not travel as they are.
  /// Notes have spaces, line breaks and punctuation, so there is no plain
  /// form to choose: always the base64url text.
  static String? _notesField(String notes) =>
      SharedNotes.isValid(notes) ? _packed(notes) : null;

  /// The base64url text of the UTF-8 bytes of [text], without the "=" that
  /// would fill it up: a link carries it as it is.
  static String _packed(String text) =>
      base64Url.encode(utf8.encode(text)).replaceAll('=', '');

  /// Letters and digits with single spaces between them (the name is valid,
  /// so its spaces are single and inside).
  static bool _isPlain(String name) {
    for (var i = 0; i < name.length; i++) {
      if (name[i] != ' ' && !_isLetterOrDigit(name[i])) return false;
    }
    return true;
  }

  // ---- Reading ----

  static SharedDrill? _readDrill(_Reader r, int sensitivity) {
    final defaults = DrillConfig.defaults;
    final DrillMode mode;
    var par = defaults.parDurationMs;
    var repeats = defaults.parRepeatCount;
    var rest = defaults.parIntervalMs;
    var stage = defaults.stageDurationMs;
    if (r.take('S')) {
      mode = DrillMode.standard;
    } else if (r.take('P')) {
      mode = DrillMode.par;
      final duration = r.number();
      if (duration == null) return null;
      par = duration;
      repeats = 1;
      if (r.take('x')) {
        final count = r.number(maxDigits: 2);
        if (count == null || !r.take('i')) return null;
        final interval = r.number();
        if (interval == null) return null;
        repeats = count;
        rest = interval;
      }
    } else if (r.take('T')) {
      mode = DrillMode.stage;
      final duration = r.number();
      if (duration == null) return null;
      stage = duration;
    } else {
      return null;
    }
    if (!r.take('.')) return null;

    final DelayMode delay;
    var fixed = defaults.fixedDelayMs;
    var randomMin = defaults.randomDelayMinMs;
    var randomMax = defaults.randomDelayMaxMs;
    if (r.take('I')) {
      delay = DelayMode.instant;
    } else if (r.take('F')) {
      delay = DelayMode.fixed;
      final ms = r.number();
      if (ms == null) return null;
      fixed = ms;
    } else if (r.take('R')) {
      delay = DelayMode.random;
      final min = r.number();
      if (min == null || !r.take('-')) return null;
      final max = r.number();
      if (max == null) return null;
      randomMin = min;
      randomMax = max;
    } else {
      return null;
    }
    if (!r.take('.')) return null;

    final name = _readName(r.field());
    if (name == null) return null;
    return SharedDrill(
      name: name,
      config: DrillConfig(
        drillMode: mode,
        delayMode: delay,
        fixedDelayMs: fixed,
        randomDelayMinMs: randomMin,
        randomDelayMaxMs: randomMax,
        parDurationMs: par,
        parRepeatCount: repeats,
        parIntervalMs: rest,
        stageDurationMs: stage,
        sensitivityPercent: sensitivity,
      ),
    );
  }

  /// A playlist, [withNotes] for the version that has the notes field
  /// behind the name. There it has to be there and hold notes.
  static SharedPlaylist? _readPlaylist(
    _Reader r,
    int sensitivity, {
    required bool withNotes,
  }) {
    if (!r.take('L.')) return null;
    final bool autoPlay;
    if (r.take('A')) {
      autoPlay = true;
    } else if (r.take('M')) {
      autoPlay = false;
    } else {
      return null;
    }
    final breakSeconds = r.number(maxDigits: 3);
    if (breakSeconds == null || !r.take('.')) return null;
    final name = _readName(r.field());
    if (name == null) return null;
    final notes = withNotes && r.take('.') ? _readNotes(r.field()) : '';
    // No field where there has to be one, or one that holds no notes.
    if (notes == null || (withNotes && notes.isEmpty)) return null;
    final drills = <SharedDrill>[];
    while (r.take('~')) {
      if (drills.length == DrillPlaylist.maxDrills) return null;
      final drill = _readDrill(r, sensitivity);
      if (drill == null) return null;
      drills.add(drill);
    }
    return SharedPlaylist(
      name: name,
      notes: notes,
      autoPlay: autoPlay,
      breakSeconds: breakSeconds,
      drills: drills,
    );
  }

  /// The name a name [field] spells, or null if it spells none.
  static String? _readName(String field) {
    if (field.isEmpty) return null;
    final String? name;
    if (field.startsWith('-')) {
      name = _unpacked(field.substring(1));
    } else {
      for (var i = 0; i < field.length; i++) {
        if (field[i] != '_' && !_isLetterOrDigit(field[i])) return null;
      }
      name = field.replaceAll('_', ' ');
    }
    return name != null && SharedName.isValid(name) ? name : null;
  }

  /// The notes a notes [field] spells, or null if it spells none.
  static String? _readNotes(String field) {
    final notes = _unpacked(field);
    return notes != null && SharedNotes.isValid(notes) ? notes : null;
  }

  /// The text that [packed] is the base64url form of, or null if it is not
  /// the one way to write a text ([_fromBase64Url], [_fromUtf8]).
  static String? _unpacked(String packed) {
    final bytes = _fromBase64Url(packed);
    return bytes == null ? null : _fromUtf8(bytes);
  }

  /// The bytes that [text] is the base64url form of, or null if it is not
  /// one. Written out here because the library's decoder throws on bad
  /// input, and this one must not.
  static List<int>? _fromBase64Url(String text) {
    if (text.isEmpty || text.length % 4 == 1) return null;
    final bytes = <int>[];
    var bits = 0;
    var held = 0;
    for (var i = 0; i < text.length; i++) {
      final value = _base64.indexOf(text[i]);
      if (value < 0) return null;
      bits = (bits << 6) | value;
      held += 6;
      if (held >= 8) {
        held -= 8;
        bytes.add((bits >> held) & 0xFF);
        bits &= (1 << held) - 1;
      }
    }
    // Bits left over belong to no byte and have to be zero.
    return bits == 0 ? bytes : null;
  }

  /// The text of [bytes] as UTF-8, or null unless they are the one correct
  /// way to write it: no cut-off character, no longer form of a shorter
  /// one, no half of a pair.
  static String? _fromUtf8(List<int> bytes) {
    final runes = <int>[];
    var i = 0;
    while (i < bytes.length) {
      final first = bytes[i++];
      if (first < 0x80) {
        runes.add(first);
        continue;
      }
      final int more;
      final int smallest;
      var rune = 0;
      if (first >= 0xC2 && first <= 0xDF) {
        more = 1;
        smallest = 0x80;
        rune = first & 0x1F;
      } else if (first >= 0xE0 && first <= 0xEF) {
        more = 2;
        smallest = 0x800;
        rune = first & 0x0F;
      } else if (first >= 0xF0 && first <= 0xF4) {
        more = 3;
        smallest = 0x10000;
        rune = first & 0x07;
      } else {
        return null;
      }
      if (i + more > bytes.length) return null;
      for (var k = 0; k < more; k++) {
        final next = bytes[i++];
        if ((next & 0xC0) != 0x80) return null;
        rune = (rune << 6) | (next & 0x3F);
      }
      if (rune < smallest ||
          rune > 0x10FFFF ||
          (rune >= 0xD800 && rune <= 0xDFFF)) {
        return null;
      }
      runes.add(rune);
    }
    return String.fromCharCodes(runes);
  }

  // ---- Check characters ----

  static const int _checkLength = 4;

  /// Digits and capital letters without I, L, O and U, which are easy to
  /// mistake for a digit or for each other.
  static const String _checkAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// The largest prime below 32^4, so every sum fits four check characters.
  static const int _checkModulus = 1048573;

  /// The text read as one number in base 257, modulo a prime. Changing one
  /// character, or swapping two neighbours, always changes the result; a
  /// text cut off somewhere else passes once in a million.
  static String _check(String payload) {
    var sum = 0;
    for (var i = 0; i < payload.length; i++) {
      sum = (sum * 257 + payload.codeUnitAt(i)) % _checkModulus;
    }
    final characters = StringBuffer();
    for (var shift = 5 * (_checkLength - 1); shift >= 0; shift -= 5) {
      characters.write(_checkAlphabet[(sum >> shift) & 31]);
    }
    return characters.toString();
  }

  // ---- Characters ----

  /// Letters and digits, then "-" and "_": the 64 characters of base64url,
  /// each at the place of its value. With "." and "~" they are every
  /// character a code can have.
  static const String _base64 =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  static bool _isLetterOrDigit(String character) {
    final value = _base64.indexOf(character);
    return value >= 0 && value < 62;
  }

  static bool _inAlphabet(String character) =>
      character == '.' || character == '~' || _base64.contains(character);
}

/// Walks a text from left to right.
class _Reader {
  _Reader(this.text, [this.position = 0]);

  final String text;
  int position;

  bool get atEnd => position >= text.length;

  /// Whether [part] comes next.
  bool at(String part) => text.startsWith(part, position);

  /// Steps over [part] if it comes next.
  bool take(String part) {
    if (!at(part)) return false;
    position += part.length;
    return true;
  }

  /// A number of one to [maxDigits] digits without a leading zero, or null.
  /// Digits only: no sign, no space, no other base. Six digits hold every
  /// value of the format (the longest stage is 200000 ms) and stay far from
  /// overflowing.
  int? number({int maxDigits = 6}) {
    final start = position;
    var value = 0;
    while (!atEnd) {
      final digit = text.codeUnitAt(position) - 0x30;
      if (digit < 0 || digit > 9) break;
      if (position - start == maxDigits) return null;
      value = value * 10 + digit;
      position++;
    }
    final digits = position - start;
    if (digits == 0) return null;
    if (digits > 1 && text[start] == '0') return null;
    return value;
  }

  /// Everything up to the next "." or "~", or to the end: the field of a
  /// name or of notes.
  String field() {
    final start = position;
    while (!atEnd && !at('.') && !at('~')) {
      position++;
    }
    return text.substring(start, position);
  }
}
