// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_code.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';

/// The characters a code is written in.
const _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~';

/// [payload] with its check characters, worked out here a second time and
/// not taken from the code under test: a code that says something the
/// encoder never would can only be written this way.
String _checked(String payload) {
  var sum = 0;
  for (final unit in payload.codeUnits) {
    sum = (sum * 257 + unit) % 1048573;
  }
  const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  final check = [
    for (final shift in [15, 10, 5, 0]) letters[(sum >> shift) & 31],
  ].join();
  return '$payload.$check';
}

/// A plain name's field as base64url, which no encoder writes.
String _packed(String name) =>
    '-${base64Url.encode(utf8.encode(name)).replaceAll('=', '')}';

DrillConfig _config({
  DrillMode mode = DrillMode.standard,
  DelayMode delay = DelayMode.instant,
  int fixed = 2000,
  int randomMin = 1000,
  int randomMax = 4000,
  int par = 2000,
  int repeats = 1,
  int rest = 5000,
  int stage = 60000,
  int sensitivity = 15,
}) =>
    DrillConfig.fromSettings(AppSettings(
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
    ));

DrillCodeResult _decode(String code, {int sensitivity = 15}) =>
    DrillCode.decode(code, sensitivityPercent: sensitivity);

SharedItem _valid(String code, {int sensitivity = 15}) {
  final result = _decode(code, sensitivity: sensitivity);
  expect(result, isA<DrillCodeValid>(), reason: code);
  return (result as DrillCodeValid).item;
}

void _refused(String code, {String? reason}) =>
    expect(_decode(code), isA<DrillCodeInvalid>(), reason: reason ?? code);

/// Every kind of drill the settings can make, at the ends of each range and
/// in the middle.
List<DrillConfig> _everyKind() => [
      _config(),
      for (final delay in [
        _config(delay: DelayMode.fixed, fixed: 0),
        _config(delay: DelayMode.fixed, fixed: 100),
        _config(delay: DelayMode.fixed, fixed: 10000),
        _config(delay: DelayMode.random, randomMin: 0, randomMax: 0),
        _config(delay: DelayMode.random, randomMin: 0, randomMax: 10000),
        _config(delay: DelayMode.random, randomMin: 2500, randomMax: 2500),
        _config(delay: DelayMode.random, randomMin: 10000, randomMax: 10000),
      ])
        delay,
      for (final par in [100, 2000, 30000])
        for (final (repeats, rest) in [
          (1, 5000),
          (2, 0),
          (4, 4000),
          (20, 30000)
        ])
          _config(
            mode: DrillMode.par,
            par: par,
            repeats: repeats,
            rest: rest,
            delay: DelayMode.random,
          ),
      for (final stage in [1000, 60000, 200000])
        _config(mode: DrillMode.stage, stage: stage, delay: DelayMode.fixed),
    ];

const _names = [
  'Bill Drill',
  'A',
  'El Presidente 2',
  // The longest: forty characters.
  'ABCDEFGHIJ KLMNOPQRST UVWXYZ 0123456789a',
  'Übung für Anfänger',
  'Упражнение',
  'Par 2.0s (dry)',
  'Bill_Drill',
  '-dash first',
  'Draw & fire! 🎯',
  // Joined emoji keep their joiner.
  'Family 👨‍👩‍👧 day',
  '{count} of {name}',
  '日本語の名前',
  // Marks as writing uses them: up to four on a letter.
  'Vie\u0302\u0301t',
  'Z\u0301\u0302\u0303\u0304',
  // A key cap: a digit, the emoji mark and an enclosing mark.
  'Stage 1\uFE0F\u20E3',
];

void main() {
  group('the format', () {
    test('writes a drill the way the issue shows it', () {
      final code = DrillCode.encodeDrill(SharedDrill(
        name: 'Bill Drill',
        config: _config(
          mode: DrillMode.par,
          par: 2000,
          repeats: 4,
          rest: 4000,
          delay: DelayMode.random,
        ),
      ));
      expect(code, _checked('1.P2000x4i4000.R1000-4000.Bill_Drill'));
    });

    test('writes a playlist with its drills', () {
      final code = DrillCode.encodePlaylist(SharedPlaylist(
        name: 'Morning routine',
        autoPlay: true,
        breakSeconds: 30,
        drills: [
          SharedDrill(
            name: 'Draw',
            config: _config(mode: DrillMode.par, par: 2000),
          ),
          SharedDrill(
            name: 'El Prez',
            config: _config(
              mode: DrillMode.stage,
              stage: 60000,
              delay: DelayMode.fixed,
            ),
          ),
        ],
      ));
      expect(
        code,
        _checked('1.L.A30.Morning_routine~P2000.I.Draw~T60000.F2000.El_Prez'),
      );
    });

    // Pinned: a code made today has to read the same in every later
    // version of the app. If one of these changes, links people have
    // already sent stop working.
    test('stays what it was', () {
      expect(_checked('1.S.I.Free_fire'), '1.S.I.Free_fire.9HJZ');
      expect(
        DrillCode.encodeDrill(
            SharedDrill(name: 'Free fire', config: _config())),
        '1.S.I.Free_fire.9HJZ',
      );
      expect(
        DrillCode.encodeDrill(SharedDrill(
          name: 'Übung 1',
          config: _config(mode: DrillMode.stage, stage: 30000),
        )),
        '1.T30000.I.-w5xidW5nIDE.Q8PV',
      );
    });

    test(
        'uses only characters a link carries as they are, and ends in a '
        'letter or digit', () {
      for (final name in _names) {
        for (final config in _everyKind()) {
          final code = DrillCode.encodeDrill(
            SharedDrill(name: name, config: config),
          )!;
          expect(
            code.split('').every(_alphabet.contains),
            isTrue,
            reason: code,
          );
          expect(code, matches(RegExp(r'[0-9A-Z]$')));
          expect(Uri.encodeComponent(code), code);
        }
      }
    });

    test('a drill is about forty characters and ten of them fit a QR code', () {
      final drill = SharedDrill(
        name: 'Bill Drill',
        config: _config(
          mode: DrillMode.par,
          repeats: 4,
          rest: 4000,
          delay: DelayMode.random,
        ),
      );
      expect(DrillCode.encodeDrill(drill)!.length, lessThan(50));
      final playlist = DrillCode.encodePlaylist(SharedPlaylist(
        name: 'Morning routine',
        autoPlay: true,
        breakSeconds: 30,
        drills: List.filled(10, drill),
      ))!;
      expect(playlist.length, lessThan(450));
    });
  });

  group('round trip', () {
    test('every drill comes back as it was sent, and its code as it was read',
        () {
      for (final name in _names) {
        for (final config in _everyKind()) {
          final code = DrillCode.encodeDrill(
            SharedDrill(name: name, config: config),
          );
          expect(code, isNotNull, reason: '$name $config');
          final drill = _valid(code!) as SharedDrill;
          expect(drill.name, name);
          expect(DrillCode.spec(drill.config), DrillCode.spec(config));
          expect(drill.config.drillMode, config.drillMode);
          expect(drill.config.delayMode, config.delayMode);
          expect(DrillCode.encodeDrill(drill), code);
        }
      }
    });

    test(
        'a playlist comes back with its drills in order, twice the same one '
        'included', () {
      final kinds = _everyKind().where((c) => c.hasLastBeep).toList();
      final drills = [
        for (var i = 0; i < DrillPlaylist.maxDrills; i++)
          SharedDrill(
            name: _names[i % _names.length],
            config: kinds[i % kinds.length],
          ),
      ];
      for (final (autoPlay, breakSeconds) in [
        (true, 0),
        (true, 30),
        (true, 120),
        (false, 10),
      ]) {
        final code = DrillCode.encodePlaylist(SharedPlaylist(
          name: 'Übungsreihe',
          autoPlay: autoPlay,
          breakSeconds: breakSeconds,
          drills: drills,
        ));
        expect(code, isNotNull);
        final playlist = _valid(code!) as SharedPlaylist;
        expect(playlist.name, 'Übungsreihe');
        expect(playlist.autoPlay, autoPlay);
        expect(playlist.breakSeconds, breakSeconds);
        expect(
          [for (final d in playlist.drills) d.name],
          [for (final d in drills) d.name],
        );
        expect(
          [for (final d in playlist.drills) DrillCode.spec(d.config)],
          [for (final d in drills) DrillCode.spec(d.config)],
        );
        expect(DrillCode.encodePlaylist(playlist), code);
      }
    });

    test('fields the mode does not use are no part of the drill', () {
      final a = _config(mode: DrillMode.stage, stage: 30000);
      final b = _config(
        mode: DrillMode.stage,
        stage: 30000,
        par: 700,
        repeats: 9,
        rest: 100,
        fixed: 300,
        randomMin: 0,
        randomMax: 9000,
      );
      expect(a == b, isFalse);
      expect(DrillCode.spec(a), 'T30000.I');
      expect(DrillCode.spec(b), DrillCode.spec(a));
      // A single par has no rest.
      expect(
        DrillCode.spec(_config(mode: DrillMode.par, rest: 100)),
        DrillCode.spec(_config(mode: DrillMode.par, rest: 30000)),
      );
      // What is left out comes back as the app's own default.
      final back = (_valid(_checked('1.T30000.I.Stage')) as SharedDrill).config;
      expect(back.parDurationMs, DrillConfig.defaults.parDurationMs);
      expect(back.parIntervalMs, DrillConfig.defaults.parIntervalMs);
      expect(back.fixedDelayMs, DrillConfig.defaults.fixedDelayMs);
    });
  });

  group('sensitivity', () {
    test('is not in the code: two drills that differ only in it share one', () {
      String? code(int sensitivity) => DrillCode.encodeDrill(SharedDrill(
            name: 'Bill Drill',
            config: _config(mode: DrillMode.par, sensitivity: sensitivity),
          ));
      expect(code(5), code(95));
    });

    test('an imported drill takes the one in use', () {
      final code = _checked('1.P2000.I.Bill_Drill');
      expect(
        (_valid(code, sensitivity: 42) as SharedDrill)
            .config
            .sensitivityPercent,
        42,
      );
      final playlist = _valid(
        _checked('1.L.A10.Routine~P2000.I.One~T30000.I.Two'),
        sensitivity: 77,
      ) as SharedPlaylist;
      expect(
        [for (final d in playlist.drills) d.config.sensitivityPercent],
        [77, 77],
      );
    });
  });

  group('what is refused', () {
    test('the helper writes codes the decoder takes', () {
      _valid(_checked('1.S.I.Free_fire'));
      _valid(_checked('1.P100.F0.A'));
      _valid(_checked('1.P30000x20i30000.R0-10000.A'));
      _valid(_checked('1.T200000.R10000-10000.A'));
      _valid(_checked('1.L.M0.List~T1000.I.A'));
    });

    test('a value outside its range, nothing pulled into it', () {
      for (final payload in [
        // Par: 100 to 30,000 ms.
        '1.P0.I.A',
        '1.P30100.I.A',
        '1.P999999.I.A',
        // Repeats: a single par has no count, more go up to 20.
        '1.P2000x0i0.I.A',
        '1.P2000x1i0.I.A',
        '1.P2000x21i0.I.A',
        // Rest: up to 30,000 ms.
        '1.P2000x2i30100.I.A',
        // Stage: 1,000 to 200,000 ms.
        '1.T0.I.A',
        '1.T200001.I.A',
        '1.T201000.I.A',
        // Delays: up to 10,000 ms, the shortest not above the longest.
        '1.S.F10100.A',
        '1.S.R0-10100.A',
        '1.S.R10100-10100.A',
        '1.S.R4000-1000.A',
        // The break of a playlist: up to 120 s.
        '1.L.A121.List~T1000.I.A',
      ]) {
        _refused(_checked(payload));
      }
    });

    test('a value no slider can show', () {
      for (final payload in [
        '1.P2050.I.A',
        '1.P50.I.A',
        '1.P2000x2i50.I.A',
        '1.T1500.I.A',
        '1.T500.I.A',
        '1.S.F250.A',
        '1.S.R1000-4050.A',
      ]) {
        _refused(_checked(payload));
      }
    });

    test('a number written any other way than in plain digits', () {
      for (final payload in [
        '1.P02000.I.A',
        '1.P+2000.I.A',
        '1.P-2000.I.A',
        '1.P0x7D0.I.A',
        '1.P2e3.I.A',
        '1.P2000.0.I.A',
        '1.P.I.A',
        '1.P2000x04i4000.I.A',
        '1.S.F02000.A',
        '1.S.R1000-04000.A',
        '1.S.R-1000-4000.A',
        '1.L.A030.List~T1000.I.A',
        '1.L.A.List~T1000.I.A',
        '01.S.I.A',
        '+1.S.I.A',
        // Far too long to be a time; refused before it is made a number.
        '1.T99999999999999999999999999999999999.I.A',
        '1.S.R0-99999999999999999999.A',
      ]) {
        _refused(_checked(payload));
      }
    });

    test('a second spelling of the same drill', () {
      for (final payload in [
        // A plain name packed as if it were not one.
        '1.S.I.${_packed('Bill Drill')}',
        // Parts in another order, or one of them twice or missing.
        '1.I.S.A',
        '1.S.I',
        '1.S.A',
        '1.S.I.I.A',
        '1.S.I.A.',
        '1.S.I.A.B',
        '1..S.I.A',
        '1.s.i.A',
        // A playlist: its parts, and a drill that could not be in one.
        '1.L.A10.List',
        '1.L.A10.List~',
        '1.L.A10.List~S.I.A',
        '1.L.X10.List~T1000.I.A',
        '1.L.A10~T1000.I.A',
        '1.L.A10.List~T1000.I.A~',
        '1.L.A10.List~~T1000.I.A',
        '1.S.I.A~T1000.I.B',
      ]) {
        _refused(_checked(payload));
      }
      // One drill more than a playlist holds.
      final drills = List.filled(DrillPlaylist.maxDrills + 1, 'T1000.I.A');
      _refused(_checked('1.L.A10.List~${drills.join('~')}'));
      _valid(_checked('1.L.A10.List~${drills.skip(1).join('~')}'));
    });

    test('a character outside the alphabet, an escape among them', () {
      final good = _checked('1.S.I.Bill_Drill');
      for (final bad in [
        good.replaceFirst('_', '%20'),
        good.replaceFirst('_', ' '),
        good.replaceFirst('_', '+'),
        ' $good',
        '$good ',
        '$good\n',
        good.replaceFirst('.', ','),
        good.replaceFirst('S', 'Ś'),
        '$good?x=1',
        '$good#',
        'https://simpleshottimer.com/d#$good',
        _checked('1.S.I.Bill%20Drill'),
        _checked('1.S.I.Bill Drill'),
        _checked('1.S.I.Bill/Drill'),
        _checked('1.S.I.<b>'),
      ]) {
        _refused(bad);
      }
    });

    test('a code that was cut off, or has the wrong check characters', () {
      final good = _checked('1.P2000x4i4000.R1000-4000.Bill_Drill');
      _valid(good);
      for (var length = 0; length < good.length; length++) {
        _refused(good.substring(0, length), reason: 'cut to $length');
      }
      _refused('${good}0');
      _refused(good.substring(0, good.length - 4));
      _refused('${good.substring(0, good.length - 4)}0000');
      _refused(good.toLowerCase());
      // Check characters are capitals; the same in small letters are not.
      final lower = good.substring(0, good.length - 4) +
          good.substring(good.length - 4).toLowerCase();
      if (lower != good) _refused(lower);
    });

    test('a text too long to read', () {
      _refused('');
      final long = _checked('1.S.I.${'A' * DrillCode.maxLength}');
      _refused(long);
      // Refused for its length before a character of it is looked at.
      _refused('1.${'~' * DrillCode.maxLength}');
      expect(
        DrillCode.encodePlaylist(SharedPlaylist(
          name: 'Long',
          autoPlay: true,
          breakSeconds: 10,
          drills: [
            for (var i = 0; i < DrillPlaylist.maxDrills; i++)
              SharedDrill(
                name: '日本語の名前の長い長い長い長い長い長い長い長い長い長い長い長い長い長い長い $i',
                config: _config(mode: DrillMode.par),
              ),
          ],
        )),
        isNull,
        reason: 'what the decoder would refuse, the encoder does not write',
      );
    });

    test('a code from a newer version asks for an update, unread', () {
      expect(_decode(_checked('3.S.I.A')), isA<DrillCodeNewer>());
      expect(_decode('3.whatever~this.is'), isA<DrillCodeNewer>());
      expect(_decode('17.Q9'), isA<DrillCodeNewer>());
      expect(_decode('999.'), isA<DrillCodeNewer>());
      // No version at all, or none this app could be older than.
      _refused(_checked('0.S.I.A'));
      _refused('1000.S.I.A');
      _refused('2');
      _refused('.S.I.A');
      _refused('v2.S.I.A');
      // A newer version's characters are still a link's characters.
      _refused('3.S I');
    });

    test('changing any one character leaves no valid code', () {
      final codes = [
        _checked('1.S.I.A'),
        _checked('1.P2000x4i4000.R1000-4000.Bill_Drill'),
        DrillCode.encodeDrill(SharedDrill(
          name: 'Übung für Anfänger',
          config: _config(mode: DrillMode.stage, delay: DelayMode.fixed),
        ))!,
        _checked('1.L.A30.Morning_routine~P2000.I.Draw~T60000.F2000.El_Prez'),
        _checked('2.L.A30.Morning_routine.U3RlZWwgYXQgN20~P2000.I.Draw'),
      ];
      for (final code in codes) {
        _valid(code);
        for (var at = 0; at < code.length; at++) {
          for (final other in '$_alphabet %+/#'.split('')) {
            if (other == code[at]) continue;
            final changed = code.replaceRange(at, at + 1, other);
            expect(
              _decode(changed),
              isNot(isA<DrillCodeValid>()),
              reason: '$changed (character ${at + 1} of $code)',
            );
          }
        }
        // Two neighbours swapped: what a hand copying a code does.
        for (var at = 0; at + 1 < code.length; at++) {
          if (code[at] == code[at + 1]) continue;
          final swapped =
              code.replaceRange(at, at + 2, '${code[at + 1]}${code[at]}');
          expect(_decode(swapped), isNot(isA<DrillCodeValid>()),
              reason: swapped);
        }
      }
    });
  });

  group('names', () {
    test('a name that is no name is refused', () {
      for (final name in [
        '',
        ' ',
        ' Bill',
        'Bill ',
        'Bill  Drill',
        'Bill\tDrill',
        'Bill\nDrill',
        'Bill\u0000Drill',
        // Forty-one characters.
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcde',
        // Text direction: the name would read backwards from here on.
        'Safe \u202Egnp.exe',
        'A\u2066B\u2069',
        'A\u200EB',
        'A\u200FB',
        'A\u061CB',
        // Invisible: two names that look alike and are not.
        'Bill\u200BDrill',
        'Bill\u200CDrill',
        'Bill\u2060Drill',
        'Bill\uFEFFDrill',
        'Bill\u00ADDrill',
        // A joiner anywhere but between two emoji.
        'Bill\u200DDrill',
        '\u200D🎯',
        '🎯\u200D',
        // Private use, a tag, a filler that shows nothing.
        'A\uE000B',
        'A\u{F0000}B',
        'A\u{E0041}B',
        'A\u3164B',
        // A letter under a pile of marks: more than four in a row.
        'Z${'\u0301' * 12}',
        'Z${'\u0301' * 5}',
        // Nothing that shows: a blank, or marks with no letter under them.
        '\u2800',
        '\uFE0F',
        '\u0301',
        '\u0301\u0302',
        // Changes to a character that cannot be seen.
        'A\uFE00B',
        'A\u{E0100}B',
        'A\u17B4B',
        // A no-break space is not the space the name dialog stores.
        'Bill\u00A0Drill',
      ]) {
        expect(
          DrillCode.encodeDrill(SharedDrill(name: name, config: _config())),
          isNull,
          reason: 'not written: ${name.runes.toList()}',
        );
        if (name.isNotEmpty) {
          _refused(
            _checked('1.S.I.${_packed(name)}'),
            reason: 'not read: ${name.runes.toList()}',
          );
        }
      }
    });

    test('bytes that are not text are refused', () {
      String field(List<int> bytes) =>
          '-${base64Url.encode(bytes).replaceAll('=', '')}';
      for (final bytes in [
        [0xC3], // cut off in the middle of a character
        [0xFF, 0x41],
        [0x80],
        [0xC0, 0x80], // a longer way to write NUL
        [0xC1, 0x81], // a longer way to write "A"
        [0xE0, 0x80, 0x80],
        [0xED, 0xA0, 0x80], // half of a pair
        [0xF4, 0x90, 0x80, 0x80], // beyond the last character there is
        [0xF8, 0x88, 0x80, 0x80, 0x80],
        [0x41, 0xC3, 0x28],
      ]) {
        _refused(_checked('1.S.I.${field(bytes)}'), reason: '$bytes');
      }
      // Base64 with bits left over, or of a length base64 never has. "IQ"
      // is "!"; "IR" would be the same byte with a stray bit behind it.
      expect((_valid(_checked('1.S.I.-IQ')) as SharedDrill).name, '!');
      _refused(_checked('1.S.I.-IR'));
      _refused(_checked('1.S.I.-w'));
      _refused(_checked('1.S.I.-'));
      _refused(_checked('1.S.I.-w5w='));
    });

    test('a name going out is made fit, and stays itself where it can', () {
      String shared(String name) => SharedDrill.of(
            CustomDrill(id: 1, name: name, config: _config()),
          ).name;
      expect(shared('Bill Drill'), 'Bill Drill');
      expect(shared('Übung für Anfänger 🎯'), 'Übung für Anfänger 🎯');
      expect(shared('Family 👨‍👩‍👧'), 'Family 👨‍👩‍👧');
      expect(shared('Runner 🏃‍♂️'), 'Runner 🏃‍♂️');
      expect(shared('Bill\u200BDrill'), 'BillDrill');
      expect(shared('Safe \u202Egnp.exe'), 'Safe gnp.exe');
      expect(shared('Bill\u200DDrill'), 'BillDrill');
      expect(shared('Bill\tDrill\u00A0two'), 'Bill Drill two');
      // A pile of marks is cut down to the four a letter may carry.
      expect(shared('Z${'\u0301' * 12}'), 'Z${'\u0301' * 4}');
      expect(shared('\u0301\u2800'), '');
      expect(shared('A\uFE00\u{E0100}B'), 'AB');
      expect(shared('A' * 60), 'A' * 40);
      expect(shared('${'A' * 39} B'), 'A' * 39);
      // Nothing left to show: such a drill cannot be shared.
      expect(shared('\u200B\u202E'), '');
      expect(
        DrillCode.encodeDrill(SharedDrill.of(
          CustomDrill(id: 1, name: '\u200B', config: _config()),
        )),
        isNull,
      );
    });

    test('whatever a name is, the one that goes out can be read again', () {
      final random = Random(92);
      const pool = [
        0x41, 0x62, 0x20, 0x20, 0x09, 0x0A, 0x00, 0xE4, 0x416, 0x4E2D, //
        0x200B, 0x200D, 0x200E, 0x202E, 0x2066, 0xFEFF, 0xFE0F, 0x0301,
        0x1F3AF, 0x1F468, 0x1F469, 0x2642, 0xE000, 0xE0041, 0xF0000, 0xD800,
        0xDC00, 0x7B, 0x7D, 0x5F, 0x2D, 0x2E, 0x7E, 0x25, 0xA0, 0x3164,
      ];
      for (var i = 0; i < 3000; i++) {
        final units = <int>[];
        for (var n = random.nextInt(70); n > 0; n--) {
          final rune = pool[random.nextInt(pool.length)];
          // Halves of pairs go in as they are: a stored name can hold them.
          units.addAll(rune > 0xFFFF && rune != 0xD800 && rune != 0xDC00
              ? String.fromCharCode(rune).codeUnits
              : [rune]);
        }
        final name = String.fromCharCodes(units);
        final drill =
            SharedDrill.of(CustomDrill(id: 1, name: name, config: _config()));
        final code = DrillCode.encodeDrill(drill);
        if (drill.name.isEmpty) {
          expect(code, isNull);
          continue;
        }
        expect(code, isNotNull, reason: '${name.runes.toList()}');
        expect((_valid(code!) as SharedDrill).name, drill.name);
      }
    });
  });

  group('what leaves the phone', () {
    test('a playlist goes out with the drills it would run, in order', () {
      final par = _config(mode: DrillMode.par);
      final saved = [
        CustomDrill(id: 1, name: 'One', config: par),
        CustomDrill(id: 2, name: 'Free fire', config: _config()),
        CustomDrill(
          id: 3,
          name: 'Three',
          config: _config(mode: DrillMode.stage),
        ),
      ];
      final shared = SharedPlaylist.of(
        const DrillPlaylist(
          id: 7,
          name: 'Routine',
          // A standard drill and one that is gone are skipped when it
          // plays, and so are not sent.
          drillIds: [3, 2, 1, 99, 3],
          autoPlay: false,
          breakSeconds: 25,
        ),
        saved,
      );
      expect(
          [for (final d in shared.drills) d.name], ['Three', 'One', 'Three']);
      expect(shared.autoPlay, isFalse);
      expect(shared.breakSeconds, 25);
      // All of it: no id of this phone is in there.
      expect(
        DrillCode.encodePlaylist(shared),
        _checked('1.L.M25.Routine~T60000.I.Three~P2000.I.One~T60000.I.Three'),
      );
    });

    test('a playlist with nothing to run has no code', () {
      final shared = SharedPlaylist.of(
        const DrillPlaylist(id: 1, name: 'Empty', drillIds: [2]),
        [CustomDrill(id: 2, name: 'Free fire', config: _config())],
      );
      expect(shared.drills, isEmpty);
      expect(DrillCode.encodePlaylist(shared), isNull);
    });

    test('a drill with a value the settings could not have made has no code',
        () {
      for (final config in [
        _config(mode: DrillMode.par, par: 0),
        _config(mode: DrillMode.par, par: 45000),
        _config(mode: DrillMode.par, par: 2050),
        _config(mode: DrillMode.par, repeats: 0),
        _config(mode: DrillMode.par, repeats: 2, rest: -100),
        _config(mode: DrillMode.stage, stage: 500),
        _config(delay: DelayMode.fixed, fixed: -1),
        _config(delay: DelayMode.random, randomMin: 5000, randomMax: 1000),
        _config(delay: DelayMode.random, randomMin: 0, randomMax: 1 << 40),
      ]) {
        expect(DrillCode.spec(config), isNull, reason: '$config');
        expect(
          DrillCode.encodeDrill(SharedDrill(name: 'A', config: config)),
          isNull,
        );
      }
    });

    test('how long a playlist takes', () {
      SharedPlaylist list({required bool autoPlay}) => SharedPlaylist(
            name: 'Routine',
            autoPlay: autoPlay,
            breakSeconds: 30,
            drills: [
              // 2 s delay, then four pars of 2 s with 4 s between: 20 s.
              SharedDrill(
                name: 'A',
                config: _config(
                  mode: DrillMode.par,
                  repeats: 4,
                  rest: 4000,
                  delay: DelayMode.fixed,
                ),
              ),
              // The middle of 1 to 4 s, then 60 s.
              SharedDrill(
                name: 'B',
                config: _config(mode: DrillMode.stage, delay: DelayMode.random),
              ),
            ],
          );
      expect(
        list(autoPlay: true).length,
        const Duration(milliseconds: 2000 + 20000 + 30000 + 2500 + 60000),
      );
      // By hand, the breaks are the user's own.
      expect(
        list(autoPlay: false).length,
        const Duration(milliseconds: 2000 + 20000 + 2500 + 60000),
      );
    });
  });

  group('notes (#108)', () {
    final draw = SharedDrill(
      name: 'Draw',
      config: _config(mode: DrillMode.par, par: 2000),
    );

    SharedPlaylist routine({String notes = '', List<SharedDrill>? drills}) =>
        SharedPlaylist(
          name: 'Morning routine',
          notes: notes,
          autoPlay: true,
          breakSeconds: 30,
          drills: drills ?? [draw],
        );

    /// A notes field, worked out here a second time like [_checked].
    String field(String notes) =>
        base64Url.encode(utf8.encode(notes)).replaceAll('=', '');

    /// The code of the routine with [field] where its notes go, written
    /// by hand.
    String withField(String field, {int version = 2}) =>
        _checked('$version.L.A30.Morning_routine.$field~P2000.I.Draw');

    String c(int rune) => String.fromCharCode(rune);

    test('a playlist with notes is version 2, the notes behind its name', () {
      final code = DrillCode.encodePlaylist(routine(notes: 'Steel at 7m'))!;
      expect(code, withField('U3RlZWwgYXQgN20'));
      // Pinned, like the version 1 codes: links people have sent have to
      // keep working.
      expect(code, '2.L.A30.Morning_routine.U3RlZWwgYXQgN20~P2000.I.Draw.T5DH');
      expect((_valid(code) as SharedPlaylist).notes, 'Steel at 7m');
    });

    test('everything else stays version 1, which the app before notes reads',
        () {
      final code = DrillCode.encodePlaylist(routine())!;
      expect(code, _checked('1.L.A30.Morning_routine~P2000.I.Draw'));
      expect((_valid(code) as SharedPlaylist).notes, isEmpty);
      for (final config in _everyKind()) {
        expect(
          DrillCode.encodeDrill(SharedDrill(name: 'A', config: config)),
          startsWith('1.'),
        );
      }
    });

    test('notes come back as they were sent', () {
      for (final notes in [
        'A',
        'Two targets at 7 m.\nDraw, two each, reload, two each.',
        'Setup\n\nThree targets, 1 m apart. Par 2.0s (dry) & more: 50%!',
        'Fire ${c(0x1F3AF)} then move',
        'a' * DrillPlaylist.maxNotesLength,
      ]) {
        final code = DrillCode.encodePlaylist(routine(notes: notes))!;
        expect(code, startsWith('2.L.'));
        expect(code.split('').every(_alphabet.contains), isTrue, reason: code);
        expect(code, matches(RegExp(r'[0-9A-Z]$')));
        final read = _valid(code) as SharedPlaylist;
        expect(read.notes, notes);
        expect(read.name, 'Morning routine');
        expect(read.autoPlay, isTrue);
        expect(read.breakSeconds, 30);
        expect(read.drills.single.name, 'Draw');
        expect(DrillCode.encode(read), code);
      }
    });

    test('a code has one version and one spelling', () {
      // Version 2 is a playlist with notes, and nothing else.
      _refused(_checked('2.S.I.A'));
      _refused(_checked('2.P2000.I.Draw'));
      _refused(_checked('2.L.A30.Morning_routine~P2000.I.Draw'));
      _refused(withField(''));
      // Version 1 has no notes field.
      _valid(withField(field('Steel at 7m')));
      _refused(withField(field('Steel at 7m'), version: 1));
      // The field is the base64url text and nothing else: not a name's
      // two forms, no padding.
      _refused(withField('-${field('Steel at 7m')}'));
      _refused(withField('Steel_at_7m'));
      _refused(withField('${field('Steel at 7m')}='));
      // "QQ" is the letter A; "QR" is the same with a bit left over.
      _valid(withField('QQ'));
      _refused(withField('QR'));
      // One field, behind the name.
      _refused(_checked('2.L.A30.Morning_routine.QQ.QQ~P2000.I.Draw'));
      _refused(_checked('2.L.A30.Morning_routine~P2000.I.Draw.QQ'));
      _refused(_checked('2.L.A30.QQ.Morning_routine~P2000.I.Draw.QQ'));
    });

    test('notes that are not fit to travel have no code', () {
      for (final notes in [
        ' A',
        'A ',
        'A  B',
        'A\n',
        '\nA',
        'A\n\n\nB',
        'A\r\nB',
        'A\tB',
        'A${c(0x202E)}B',
        'A${c(0x200B)}B',
        'A${c(0x2028)}B',
        'A${c(0xA0)}B',
        'A\n${c(0xFE0F)}\nB',
        'a' * (DrillPlaylist.maxNotesLength + 1),
      ]) {
        final runes = notes.runes.take(12).toList();
        expect(DrillCode.encodePlaylist(routine(notes: notes)), isNull,
            reason: 'not written: $runes');
        _refused(withField(field(notes)), reason: 'not read: $runes');
      }
      // Bytes that are no text: 0xFF, and a long form of the letter A.
      _refused(withField('_w'));
      _refused(withField('wYE'));
    });

    test('what leaves the phone is made fit first', () {
      final shared = SharedPlaylist.of(
        const DrillPlaylist(
          id: 1,
          name: 'Routine',
          notes: '  Setup:   two targets \r\n\n\n\tDraw,  fire',
          drillIds: [1],
        ),
        [
          CustomDrill(id: 1, name: 'Draw', config: _config(mode: DrillMode.par))
        ],
      );
      expect(shared.notes, 'Setup: two targets\n\nDraw, fire');
      expect(
        (_valid(DrillCode.encodePlaylist(shared)!) as SharedPlaylist).notes,
        shared.notes,
      );
    });

    test('the fullest playlist with full notes still gets a link', () {
      final notes = ('Steel at 7 m, two each. ' * 30)
          .substring(0, DrillPlaylist.maxNotesLength)
          .trim();
      final full = routine(
        notes: notes,
        drills: [
          for (var i = 0; i < DrillPlaylist.maxDrills; i++)
            SharedDrill(
              // The longest: forty characters.
              name: 'ABCDEFGHIJ KLMNOPQRST UVWXYZ 0123456789a',
              config: _config(
                mode: DrillMode.par,
                par: 30000,
                repeats: 20,
                rest: 30000,
                delay: DelayMode.random,
                randomMin: 10000,
                randomMax: 10000,
              ),
            ),
        ],
      );
      final code = DrillCode.encodePlaylist(full)!;
      // More than a code could be before notes: why the limit moved.
      expect(code.length, greaterThan(2000));
      expect(code.length, lessThanOrEqualTo(DrillCode.maxLength));
      final read = _valid(code) as SharedPlaylist;
      expect(read.notes, notes);
      expect(read.drills, hasLength(DrillPlaylist.maxDrills));
    });

    test('more than a link holds is not written', () {
      final code = DrillCode.encodePlaylist(routine(
        notes: List.filled(DrillPlaylist.maxNotesLength, c(0x0436)).join(),
        drills: [
          for (var i = 0; i < DrillPlaylist.maxDrills; i++)
            SharedDrill(
              name: '${List.filled(30, c(0x0436)).join()} $i',
              config: _config(mode: DrillMode.par),
            ),
        ],
      ));
      expect(code, isNull);
    });
  });

  group('fuzz', () {
    test('no text makes the decoder throw, and what it takes is one spelling',
        () {
      final random = Random(1992);
      final seeds = [
        _checked('1.S.I.A'),
        _checked('1.P2000x4i4000.R1000-4000.Bill_Drill'),
        _checked('1.T60000.F2000.-w5xidW5nIDE'),
        _checked('1.L.A30.Morning_routine~P2000.I.Draw~T60000.F2000.El_Prez'),
        _checked('2.L.A30.Morning_routine.U3RlZWwgYXQgN20~P2000.I.Draw'),
      ];
      String randomText(String from, int length) => String.fromCharCodes([
            for (var i = 0; i < length; i++)
              from.codeUnitAt(random.nextInt(from.length)),
          ]);
      var taken = 0;
      void feed(String text) {
        final DrillCodeResult result;
        try {
          result = _decode(text);
        } catch (error) {
          fail('decode threw $error for ${text.codeUnits}');
        }
        if (result case DrillCodeValid(:final item)) {
          taken++;
          expect(DrillCode.encode(item), text);
        }
      }

      for (var i = 0; i < 20000; i++) {
        // Any characters at all, halves of pairs and NUL included.
        feed(String.fromCharCodes([
          for (var n = random.nextInt(60); n > 0; n--) random.nextInt(0x10000),
        ]));
        // The alphabet, and what a code is mostly made of.
        feed(randomText(_alphabet, random.nextInt(80)));
        feed(
            '1.${randomText('SPTIFRLAMxi0123456789.-~_ab', random.nextInt(40))}');
        feed(_checked(
          '1.${randomText('SPTIFRLAMxi0123456789.-~_ab', random.nextInt(30))}',
        ));
        // A real code with a few characters changed, added or dropped.
        var damaged = seeds[random.nextInt(seeds.length)];
        for (var n = 1 + random.nextInt(3); n > 0 && damaged.isNotEmpty; n--) {
          final at = random.nextInt(damaged.length);
          final other = _alphabet[random.nextInt(_alphabet.length)];
          damaged = switch (random.nextInt(3)) {
            0 => damaged.replaceRange(at, at + 1, other),
            1 => damaged.replaceRange(at, at, other),
            _ => damaged.replaceRange(at, at + 1, ''),
          };
        }
        feed(damaged);
        // The same damage under check characters that fit, so the reading
        // itself is tried and not only the check.
        feed(_checked(damaged.substring(
          0,
          max(0, damaged.length - 5),
        )));
      }
      for (final seed in seeds) {
        feed(seed);
      }
      expect(taken, greaterThanOrEqualTo(seeds.length));
    });
  });
}
