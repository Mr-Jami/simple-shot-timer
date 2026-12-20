// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_code.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_import.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_import_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

DrillConfig _par(int ms, {int sensitivity = 15}) =>
    DrillConfig.fromSettings(AppSettings(
      drillMode: DrillMode.par,
      parDurationMs: ms,
      sensitivityPercent: sensitivity,
    ));

final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  stageDurationMs: 30000,
));

SharedDrill _drill(String name, DrillConfig config) =>
    SharedDrill(name: name, config: config);

SharedPlaylist _playlist(
  String name,
  List<SharedDrill> drills, {
  bool autoPlay = true,
  int breakSeconds = 10,
  String notes = '',
}) =>
    SharedPlaylist(
      name: name,
      notes: notes,
      autoPlay: autoPlay,
      breakSeconds: breakSeconds,
      drills: drills,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> open({
    List<CustomDrill> drills = const [],
    List<DrillPlaylist> playlists = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.saveDrills(drills);
    await service.savePlaylists(playlists);
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  ImportPlan plan(ProviderContainer c, SharedItem item) => ImportPlan.of(
        item,
        drills: c.read(customDrillsProvider),
        playlists: c.read(drillPlaylistsProvider),
      );

  group('a shared drill', () {
    test('is added under its name, and nothing else changes', () async {
      final c = await open(drills: [
        CustomDrill(id: 1, name: 'Dot drill', config: _par(5000)),
      ]);
      final settings = c.read(settingsProvider);
      final shared = _drill('Bill Drill', _par(2000, sensitivity: 60));

      final before = plan(c, shared);
      expect(before.alreadySaved, isFalse);
      expect(before.renamed, isFalse);
      expect(before.noRoom, isFalse);
      // Looking at the plan saves nothing.
      expect(c.read(customDrillsProvider), hasLength(1));

      final saved = await c.read(drillImporterProvider).save(shared);
      expect(saved.name, 'Bill Drill');
      final drills = c.read(customDrillsProvider);
      expect([for (final d in drills) d.name], ['Dot drill', 'Bill Drill']);
      // A new id from this phone, never one from the code.
      expect(drills.last.id, 2);
      expect(drills.last.config, shared.config);
      // The drill that was there is untouched, and so is the timer's setup.
      expect(drills.first.config, _par(5000));
      expect(c.read(settingsProvider), same(settings));
      expect(c.read(drillPlaylistsProvider), isEmpty);
      // And it is on disk.
      expect(
        [for (final d in c.read(settingsServiceProvider).loadDrills()) d.name],
        ['Dot drill', 'Bill Drill'],
      );
    });

    test('that is saved already is reported, not added twice', () async {
      final c = await open(drills: [
        CustomDrill(id: 4, name: 'Bill Drill', config: _par(2000)),
      ]);
      // The name in another case, another sensitivity, and other values in
      // the fields a single par does not use: still that drill.
      final shared = _drill(
        'bill drill',
        DrillConfig.fromSettings(const AppSettings(
          drillMode: DrillMode.par,
          parDurationMs: 2000,
          parIntervalMs: 700,
          stageDurationMs: 9000,
          sensitivityPercent: 80,
        )),
      );
      final p = plan(c, shared) as DrillImportPlan;
      expect(p.alreadySaved, isTrue);
      expect(p.drill.existingId, 4);
      expect(p.name, 'Bill Drill');

      final saved = await c.read(drillImporterProvider).save(shared);
      expect(saved.alreadySaved, isTrue);
      expect(c.read(customDrillsProvider), hasLength(1));
      expect(c.read(customDrillsProvider).single.config, _par(2000));
    });

    test('never replaces a drill of the same name: it gets a name of its own',
        () async {
      final c = await open(drills: [
        CustomDrill(id: 1, name: 'Bill Drill', config: _par(2000)),
        CustomDrill(id: 2, name: 'Bill Drill (2)', config: _par(2500)),
      ]);
      final shared = _drill('BILL DRILL', _par(3000));
      final p = plan(c, shared);
      expect(p.alreadySaved, isFalse);
      expect(p.renamed, isTrue);
      expect(p.sharedName, 'BILL DRILL');
      expect(p.name, 'BILL DRILL (3)');

      await c.read(drillImporterProvider).save(shared);
      final drills = c.read(customDrillsProvider);
      expect(
        [for (final d in drills) (d.id, d.name, d.config.parDurationMs)],
        [
          (1, 'Bill Drill', 2000),
          (2, 'Bill Drill (2)', 2500),
          (3, 'BILL DRILL (3)', 3000),
        ],
      );
    });

    test('opened a second time, the link finds the drill it was saved as',
        () async {
      final c = await open(drills: [
        CustomDrill(id: 1, name: 'Draw', config: _par(2000)),
      ]);
      final shared = _drill('Draw', _par(3000));
      expect(plan(c, shared).name, 'Draw (2)');
      await c.read(drillImporterProvider).save(shared);
      expect(c.read(customDrillsProvider), hasLength(2));

      // The same link again: it is there, under the name it was given.
      final again = plan(c, shared);
      expect(again.alreadySaved, isTrue);
      expect(again.name, 'Draw (2)');
      expect(again.canAdd, isFalse);
      await c.read(drillImporterProvider).save(shared);
      expect(
        [for (final d in c.read(customDrillsProvider)) d.name],
        ['Draw', 'Draw (2)'],
      );

      // A numbered name alone makes no match: what it runs has to be the
      // same, and the name has to be this one with a number.
      expect(plan(c, _drill('Draw', _par(4000))).name, 'Draw (3)');
      expect(plan(c, _drill('Dra', _par(3000))).alreadySaved, isFalse);
      expect(plan(c, _drill('Draw (2)', _par(3000))).alreadySaved, isTrue);
    });

    test('a long name makes room for its number', () async {
      final long = 'A' * CustomDrill.maxNameLength;
      final c = await open(drills: [
        CustomDrill(id: 1, name: long, config: _par(2000)),
      ]);
      final p = plan(c, _drill(long, _par(3000)));
      expect(p.name, '${'A' * 36} (2)');
      expect(p.name.length, CustomDrill.maxNameLength);
    });

    test('is not added once the list is full', () async {
      final c = await open(drills: [
        for (var i = 1; i <= ImportPlan.maxSavedDrills; i++)
          CustomDrill(id: i, name: 'Drill $i', config: _par(2000)),
      ]);
      final shared = _drill('One more', _par(3000));
      expect(plan(c, shared).noRoom, isTrue);
      final saved = await c.read(drillImporterProvider).save(shared);
      expect(saved.noRoom, isTrue);
      expect(
          c.read(customDrillsProvider), hasLength(ImportPlan.maxSavedDrills));
      // One that is there already is still found, and found saved.
      final known = plan(c, _drill('Drill 7', _par(2000)));
      expect(known.alreadySaved, isTrue);
      expect(known.noRoom, isFalse);
    });
  });

  group('a shared playlist', () {
    test('brings its drills, uses the ones that are there and keeps the order',
        () async {
      final c = await open(
        drills: [
          CustomDrill(id: 3, name: 'Bill Drill', config: _par(2000)),
          CustomDrill(id: 5, name: 'Stage', config: _par(9000)),
        ],
        playlists: [
          const DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [3]),
        ],
      );
      final bill = _drill('Bill Drill', _par(2000));
      final shared = _playlist(
        'Match day',
        [
          bill,
          // New.
          _drill('El Prez', _stage),
          // The name of a saved drill that runs something else.
          _drill('Stage', _stage),
          // The same drill a second time: one drill, twice in the list.
          bill,
          _drill('El Prez', _stage),
        ],
        autoPlay: false,
        breakSeconds: 45,
      );

      final p = plan(c, shared) as PlaylistImportPlan;
      expect(p.alreadySaved, isFalse);
      expect(p.renamed, isFalse);
      expect([for (final d in p.drills) d.name],
          ['Bill Drill', 'El Prez', 'Stage (2)', 'Bill Drill', 'El Prez']);
      expect([for (final d in p.newDrills) d.name], ['El Prez', 'Stage (2)']);

      await c.read(drillImporterProvider).save(shared);
      final drills = c.read(customDrillsProvider);
      expect(
        [for (final d in drills) (d.id, d.name)],
        [(3, 'Bill Drill'), (5, 'Stage'), (6, 'El Prez'), (7, 'Stage (2)')],
      );
      // The saved drill named Stage is what it was.
      expect(drills[1].config, _par(9000));
      final playlists = c.read(drillPlaylistsProvider);
      expect(playlists, hasLength(2));
      expect(playlists.first.drillIds, [3]);
      final added = playlists.last;
      expect(added.id, 2);
      expect(added.name, 'Match day');
      expect(added.drillIds, [3, 6, 7, 3, 6]);
      expect(added.autoPlay, isFalse);
      expect(added.breakSeconds, 45);
      // Every id in it is a saved drill.
      expect(added.playableFrom(drills), hasLength(5));
      expect(
        c.read(settingsServiceProvider).loadPlaylists().last.drillIds,
        [3, 6, 7, 3, 6],
      );
    });

    test(
        'that is saved already, with the same drills and settings, is '
        'reported', () async {
      final c = await open(
        drills: [
          CustomDrill(id: 1, name: 'Bill Drill', config: _par(2000)),
          CustomDrill(id: 2, name: 'El Prez', config: _stage),
          // In the stored playlist, but skipped when it plays and so not
          // in what was shared.
          CustomDrill(
            id: 3,
            name: 'Free fire',
            config: DrillConfig.fromSettings(const AppSettings()),
          ),
        ],
        playlists: [
          const DrillPlaylist(
            id: 1,
            name: 'Match day',
            drillIds: [1, 3, 2, 1],
            breakSeconds: 30,
          ),
        ],
      );
      final drills = [
        _drill('Bill Drill', _par(2000)),
        _drill('El Prez', _stage),
        _drill('Bill Drill', _par(2000)),
      ];
      final same = _playlist('match DAY', drills, breakSeconds: 30);
      expect(plan(c, same).alreadySaved, isTrue);
      expect(plan(c, same).name, 'Match day');
      final saved = await c.read(drillImporterProvider).save(same);
      expect(saved.alreadySaved, isTrue);
      expect(c.read(drillPlaylistsProvider), hasLength(1));
      expect(c.read(customDrillsProvider), hasLength(3));

      // Anything different makes it another playlist, under another name.
      for (final other in [
        _playlist('Match day', drills, breakSeconds: 31),
        _playlist('Match day', drills, breakSeconds: 30, autoPlay: false),
        _playlist('Match day', drills.reversed.toList().sublist(1),
            breakSeconds: 30),
        _playlist('Match day', [...drills, _drill('New', _par(700))],
            breakSeconds: 30),
      ]) {
        final p = plan(c, other);
        expect(p.alreadySaved, isFalse);
        expect(p.name, 'Match day (2)');
      }
    });

    test(
        'comes with its notes, and is the same playlist only with the same '
        'notes (#108)', () async {
      final c = await open();
      final drills = [_drill('Bill Drill', _par(2000))];
      final shared = _playlist(
        'Match day',
        drills,
        notes: 'Two targets at 7 m.\n\nBring 60 rounds.',
      );

      final first = plan(c, shared) as PlaylistImportPlan;
      expect(first.notes, shared.notes);
      await c.read(drillImporterProvider).save(shared);
      final saved = c.read(drillPlaylistsProvider).single;
      expect(saved.notes, 'Two targets at 7 m.\n\nBring 60 rounds.');
      expect(
        c.read(settingsServiceProvider).loadPlaylists().single.notes,
        saved.notes,
      );

      // The same link again finds it.
      expect(plan(c, shared).alreadySaved, isTrue);
      // Without the notes, or with others, it is another playlist. An
      // import only ever adds: nothing is written over.
      for (final other in [
        _playlist('Match day', drills),
        _playlist('Match day', drills, notes: 'Bring 80 rounds.'),
      ]) {
        final p = plan(c, other);
        expect(p.alreadySaved, isFalse);
        expect(p.name, 'Match day (2)');
      }
    });

    test('notes are compared as they would travel', () async {
      // Typed with spaces and empty lines that sharing takes out.
      final c = await open(
        drills: [CustomDrill(id: 1, name: 'Bill Drill', config: _par(2000))],
        playlists: [
          const DrillPlaylist(
            id: 1,
            name: 'Match day',
            notes: 'Two  targets at 7 m. \n\n\n  Bring 60 rounds.',
            drillIds: [1],
          ),
        ],
      );
      final own = SharedPlaylist.of(
        c.read(drillPlaylistsProvider).single,
        c.read(customDrillsProvider),
      );
      expect(own.notes, 'Two targets at 7 m.\n\nBring 60 rounds.');
      // The user's own link, opened on the phone it came from.
      expect(plan(c, own).alreadySaved, isTrue);
      expect(c.read(drillPlaylistsProvider).single.notes,
          'Two  targets at 7 m. \n\n\n  Bring 60 rounds.');
    });

    test('opened a second time, the link finds the playlist it was saved as',
        () async {
      final c = await open(
        drills: [CustomDrill(id: 1, name: 'One', config: _par(2000))],
        playlists: [
          const DrillPlaylist(id: 1, name: 'Routine', drillIds: [1]),
        ],
      );
      // Same name, another drill in it: a playlist of its own.
      final shared = _playlist('Routine', [_drill('Two', _stage)]);
      expect(plan(c, shared).name, 'Routine (2)');
      await c.read(drillImporterProvider).save(shared);
      expect(c.read(drillPlaylistsProvider), hasLength(2));

      final again = plan(c, shared);
      expect(again.alreadySaved, isTrue);
      expect(again.name, 'Routine (2)');
      await c.read(drillImporterProvider).save(shared);
      expect(c.read(drillPlaylistsProvider), hasLength(2));
      expect(c.read(customDrillsProvider), hasLength(2));
    });

    test('is not added once there is no room for it or for its drills',
        () async {
      final full = await open(playlists: [
        for (var i = 1; i <= ImportPlan.maxSavedPlaylists; i++)
          DrillPlaylist(id: i, name: 'List $i'),
      ]);
      final shared = _playlist('One more', [_drill('A', _par(2000))]);
      expect(plan(full, shared).noRoom, isTrue);
      await full.read(drillImporterProvider).save(shared);
      expect(full.read(customDrillsProvider), isEmpty);
      expect(full.read(drillPlaylistsProvider),
          hasLength(ImportPlan.maxSavedPlaylists));

      final almost = await open(drills: [
        for (var i = 1; i < ImportPlan.maxSavedDrills; i++)
          CustomDrill(id: i, name: 'Drill $i', config: _par(2000)),
      ]);
      // One new drill still fits, two do not.
      expect(
        plan(almost, _playlist('P', [_drill('A', _par(700))])).noRoom,
        isFalse,
      );
      expect(
        plan(
          almost,
          _playlist('P', [_drill('A', _par(700)), _drill('B', _par(800))]),
        ).noRoom,
        isTrue,
      );
    });

    test('what a code holds is what gets saved', () async {
      final c = await open();
      final item = (DrillCode.decode(
        DrillCode.encodePlaylist(_playlist('Routine', [
          _drill('Übung 1', _par(2000)),
          _drill('El Prez', _stage),
        ]))!,
        sensitivityPercent: 33,
      ) as DrillCodeValid)
          .item;
      await c.read(drillImporterProvider).save(item);
      final drills = c.read(customDrillsProvider);
      expect([for (final d in drills) d.name], ['Übung 1', 'El Prez']);
      // The sensitivity in use here, not the sender's.
      expect([for (final d in drills) d.config.sensitivityPercent], [33, 33]);
      expect(c.read(drillPlaylistsProvider).single.drillIds, [1, 2]);
    });

    test('what a code with notes holds is what gets saved (#108)', () async {
      final c = await open();
      final code = DrillCode.encodePlaylist(_playlist(
        'Routine',
        [_drill('El Prez', _stage)],
        notes: 'Three targets, 1 m apart.\nTurn, draw, two each.',
      ))!;
      expect(code, startsWith('2.'));
      final item =
          (DrillCode.decode(code, sensitivityPercent: 33) as DrillCodeValid)
              .item;
      await c.read(drillImporterProvider).save(item);
      expect(
        c.read(drillPlaylistsProvider).single.notes,
        'Three targets, 1 m apart.\nTurn, draw, two each.',
      );
    });
  });
}
