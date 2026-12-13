// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';

DrillConfig _config(AppSettings s) => DrillConfig.fromSettings(s);

final _par = _config(const AppSettings(drillMode: DrillMode.par));
final _stage = _config(const AppSettings(drillMode: DrillMode.stage));
final _standard = _config(const AppSettings());

void main() {
  group('DrillPlaylist list encoding', () {
    test('round-trips every field', () {
      const playlists = [
        DrillPlaylist(
          id: 1,
          name: 'Warm-up',
          drillIds: [3, 1, 3],
          autoPlay: false,
          breakSeconds: 45,
        ),
        DrillPlaylist(id: 2, name: 'Empty'),
      ];
      final decoded =
          DrillPlaylist.decodeList(DrillPlaylist.encodeList(playlists));

      expect(decoded, hasLength(2));
      expect(decoded[0].id, 1);
      expect(decoded[0].name, 'Warm-up');
      expect(decoded[0].drillIds, [3, 1, 3]);
      expect(decoded[0].autoPlay, isFalse);
      expect(decoded[0].breakSeconds, 45);
      expect(decoded[1].drillIds, isEmpty);
      expect(decoded[1].autoPlay, isTrue);
      expect(decoded[1].breakSeconds, DrillPlaylist.defaultBreakSeconds);
    });

    test('nothing stored, or a corrupt blob, is an empty list', () {
      expect(DrillPlaylist.decodeList(null), isEmpty);
      expect(DrillPlaylist.decodeList(''), isEmpty);
      expect(DrillPlaylist.decodeList('{not json'), isEmpty);
      expect(DrillPlaylist.decodeList('{"id": 1}'), isEmpty);
    });

    test('skips entries without an id or a name and keeps the rest', () {
      final decoded = DrillPlaylist.decodeList(jsonEncode([
        {'name': 'No id'},
        {'id': 1, 'name': '   '},
        'not a map',
        {'id': 2, 'name': '  Keeps   this  '},
      ]));
      expect(decoded.single.id, 2);
      expect(decoded.single.name, 'Keeps this');
    });

    test('falls back on values of the wrong kind', () {
      final decoded = DrillPlaylist.decodeList(jsonEncode([
        {
          'id': 1,
          'name': 'Odd',
          'drill_ids': [1, 'two', 3.5, null, 4],
          'auto_play': 'yes',
          'break_seconds': 'long',
        },
        {'id': 2, 'name': 'No list', 'drill_ids': 7},
      ]));
      expect(decoded[0].drillIds, [1, 4]);
      expect(decoded[0].autoPlay, isTrue);
      expect(decoded[0].breakSeconds, DrillPlaylist.defaultBreakSeconds);
      expect(decoded[1].drillIds, isEmpty);
    });

    test('pulls the break into its range and cuts an overlong list', () {
      final decoded = DrillPlaylist.decodeList(
        '[{"id": 1, "name": "A", "break_seconds": 1e400},'
        ' {"id": 2, "name": "B", "break_seconds": 900},'
        ' {"id": 3, "name": "C", "break_seconds": -5,'
        '  "drill_ids": ${jsonEncode(List.filled(50, 1))}}]',
      );
      expect(decoded[0].breakSeconds, DrillPlaylist.defaultBreakSeconds);
      expect(decoded[1].breakSeconds, DrillPlaylist.maxBreakSeconds);
      expect(decoded[2].breakSeconds, 0);
      expect(decoded[2].drillIds, hasLength(DrillPlaylist.maxDrills));
      expect(decoded[2].isFull, isTrue);
    });
  });

  group('the drills of a playlist', () {
    final drills = [
      CustomDrill(id: 1, name: 'Par', config: _par),
      CustomDrill(id: 2, name: 'Standard', config: _standard),
      CustomDrill(id: 3, name: 'Stage', config: _stage),
    ];

    test(
        'come in playlist order, repeats included, without ones that are '
        'gone', () {
      const playlist = DrillPlaylist(id: 1, name: 'P', drillIds: [3, 9, 1, 3]);
      expect(
        playlist.playableFrom(drills).map((d) => d.name),
        ['Stage', 'Par', 'Stage'],
      );
      expect(playlist.canPlay(drills), isTrue);
    });

    test('only those with a last beep are played', () {
      const playlist = DrillPlaylist(id: 1, name: 'P', drillIds: [1, 2, 3]);
      expect(
        playlist.playableFrom(drills).map((d) => d.name),
        ['Par', 'Stage'],
      );
      const standardOnly = DrillPlaylist(id: 2, name: 'S', drillIds: [2, 2]);
      expect(standardOnly.canPlay(drills), isFalse);
    });
  });

  group('DrillConfig.hasLastBeep', () {
    test('par and stage drills have one, a standard drill does not', () {
      expect(_par.hasLastBeep, isTrue);
      expect(_stage.hasLastBeep, isTrue);
      expect(_standard.hasLastBeep, isFalse);
    });

    test('a par or stage drill without a time has none', () {
      expect(
        _config(const AppSettings(drillMode: DrillMode.par, parDurationMs: 0))
            .hasLastBeep,
        isFalse,
      );
      expect(
        _config(const AppSettings(
          drillMode: DrillMode.stage,
          stageDurationMs: 0,
        )).hasLastBeep,
        isFalse,
      );
    });
  });
}
