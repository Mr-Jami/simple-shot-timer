// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

final _par =
    DrillConfig.fromSettings(const AppSettings(drillMode: DrillMode.par));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late ProviderContainer container;

  ProviderContainer open() => ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = open();
  });

  tearDown(() => container.dispose());

  DrillPlaylistsNotifier notifier() =>
      container.read(drillPlaylistsProvider.notifier);
  List<DrillPlaylist> playlists() => container.read(drillPlaylistsProvider);
  List<DrillPlaylist> persisted() => SettingsService(prefs).loadPlaylists();
  CustomDrillsNotifier drills() =>
      container.read(customDrillsProvider.notifier);

  /// Saves drills 1..[count], all playable.
  Future<void> saveDrills(int count) async {
    for (var i = 1; i <= count; i++) {
      await drills().add('Drill $i', _par);
    }
  }

  group('DrillPlaylistsNotifier', () {
    test('starts empty', () {
      expect(playlists(), isEmpty);
    });

    test('add creates an empty playlist with auto-play, ids counting up',
        () async {
      final first = await notifier().add('  Warm   up ');
      final second = await notifier().add('Match prep');

      expect(first!.id, 1);
      expect(first.name, 'Warm up');
      expect(first.drillIds, isEmpty);
      expect(first.autoPlay, isTrue);
      expect(first.breakSeconds, DrillPlaylist.defaultBreakSeconds);
      expect(second!.id, 2);
      expect(persisted().map((p) => p.name), ['Warm up', 'Match prep']);
    });

    test('a blank name adds nothing', () async {
      expect(await notifier().add('   '), isNull);
      expect(playlists(), isEmpty);
    });

    test('findByName ignores case and spacing, and the excluded id', () async {
      final p = await notifier().add('Warm up');
      expect(notifier().findByName('  warm  UP')?.id, p!.id);
      expect(notifier().findByName('warm up', excludeId: p.id), isNull);
      expect(notifier().findByName('Other'), isNull);
    });

    test('rename, auto-play and break are stored', () async {
      final p = await notifier().add('A');
      await notifier().rename(p!.id, ' B ');
      await notifier().setAutoPlay(p.id, false);
      await notifier().setBreakSeconds(p.id, 500);

      final stored = persisted().single;
      expect(stored.name, 'B');
      expect(stored.autoPlay, isFalse);
      expect(stored.breakSeconds, DrillPlaylist.maxBreakSeconds);
    });

    test('drills are added at the end, the same one as often as wanted',
        () async {
      await saveDrills(2);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 2);
      await notifier().addDrill(p.id, 1);
      await notifier().addDrill(p.id, 2);

      expect(playlists().single.drillIds, [2, 1, 2]);
      expect(persisted().single.drillIds, [2, 1, 2]);
    });

    test('a full playlist takes no more', () async {
      await saveDrills(1);
      final p = await notifier().add('A');
      for (var i = 0; i < DrillPlaylist.maxDrills + 3; i++) {
        await notifier().addDrill(p!.id, 1);
      }
      expect(playlists().single.drillIds, hasLength(DrillPlaylist.maxDrills));
    });

    test('removeDrillAt takes out one entry, by its place', () async {
      await saveDrills(2);
      final p = await notifier().add('A');
      for (final id in [1, 2, 1]) {
        await notifier().addDrill(p!.id, id);
      }
      await notifier().removeDrillAt(p!.id, 2);
      expect(playlists().single.drillIds, [1, 2]);
      await notifier().removeDrillAt(p.id, 7);
      expect(playlists().single.drillIds, [1, 2]);
    });

    test('moveDrill puts an entry where it is told to', () async {
      await saveDrills(4);
      final p = await notifier().add('A');
      for (final id in [1, 2, 3, 4]) {
        await notifier().addDrill(p!.id, id);
      }
      await notifier().moveDrill(p!.id, 0, 2);
      expect(playlists().single.drillIds, [2, 3, 1, 4]);
      await notifier().moveDrill(p.id, 3, 0);
      expect(playlists().single.drillIds, [4, 2, 3, 1]);
      expect(persisted().single.drillIds, [4, 2, 3, 1]);
    });

    test('moveDrill takes a place past the end for the end', () async {
      await saveDrills(2);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 1);
      await notifier().addDrill(p.id, 2);
      await notifier().moveDrill(p.id, 0, 9);
      expect(playlists().single.drillIds, [2, 1]);
    });

    test('notes are stored trimmed, and empty ones take them away (#108)',
        () async {
      final p = await notifier().add('A');
      await notifier().setNotes(p!.id, '  Two targets.\r\nDraw, two each. \n');
      expect(playlists().single.notes, 'Two targets.\nDraw, two each.');
      expect(persisted().single.notes, 'Two targets.\nDraw, two each.');
      // Nothing else of the playlist changes with them.
      expect(persisted().single.name, 'A');
      expect(persisted().single.autoPlay, isTrue);

      await notifier().setNotes(p.id, 'a' * 700);
      expect(persisted().single.notes, hasLength(DrillPlaylist.maxNotesLength));

      await notifier().setNotes(p.id, '  \n ');
      expect(playlists().single.notes, isEmpty);
      expect(persisted().single.notes, isEmpty);
      expect(prefs.getString('drill_playlists'), isNot(contains('notes')));
    });

    test(
        'move puts a playlist where it is told to, and a new one still goes '
        'to the end (#108)', () async {
      for (final name in ['A', 'B', 'C', 'D']) {
        await notifier().add(name);
      }
      await notifier().move(0, 2);
      expect(playlists().map((p) => p.name), ['B', 'C', 'A', 'D']);
      await notifier().move(3, 0);
      expect(playlists().map((p) => p.name), ['D', 'B', 'C', 'A']);
      expect(persisted().map((p) => p.name), ['D', 'B', 'C', 'A']);
      // Each keeps its id, which is what a page and the player go by.
      expect(persisted().map((p) => p.id), [4, 2, 3, 1]);

      final e = await notifier().add('E');
      expect(e!.id, 5);
      expect(persisted().map((p) => p.name), ['D', 'B', 'C', 'A', 'E']);
    });

    test('the notes stay through every other change to the playlist (#108)',
        () async {
      await saveDrills(3);
      final other = await notifier().add('Other');
      final p = await notifier().add('A');
      const notes = 'Two targets at 7 m.\nDraw, two each.';
      await notifier().setNotes(other!.id, 'Bring 60 rounds.');
      await notifier().setNotes(p!.id, notes);

      final changes = <String, Future<void> Function()>{
        'rename': () => notifier().rename(p.id, 'B'),
        'auto-play': () => notifier().setAutoPlay(p.id, false),
        'break': () => notifier().setBreakSeconds(p.id, 45),
        'add drill 1': () => notifier().addDrill(p.id, 1),
        'add drill 2': () => notifier().addDrill(p.id, 2),
        'add drill 3': () => notifier().addDrill(p.id, 3),
        'add to the other one': () => notifier().addDrill(other.id, 2),
        'move a drill': () => notifier().moveDrill(p.id, 0, 2),
        'remove a drill': () => notifier().removeDrillAt(p.id, 0),
        'move the playlist': () => notifier().move(1, 0),
        // Rewrites every playlist that has the drill.
        'delete a saved drill': () => drills().delete(1),
      };
      for (final MapEntry(key: change, value: make) in changes.entries) {
        await make();
        for (final list in [playlists(), persisted()]) {
          expect(
            list.firstWhere((x) => x.id == p.id).notes,
            notes,
            reason: change,
          );
          expect(
            list.firstWhere((x) => x.id == other.id).notes,
            'Bring 60 rounds.',
            reason: change,
          );
        }
      }

      // And the changes were made.
      final stored = persisted();
      expect(stored.map((x) => x.name), ['B', 'Other']);
      expect(stored.first.autoPlay, isFalse);
      expect(stored.first.breakSeconds, 45);
      expect(stored.first.drillIds, [3]);
      expect(stored.last.drillIds, [2]);
    });

    test('a move that changes nothing writes nothing', () async {
      await notifier().add('A');
      await notifier().add('B');
      final before = playlists();
      await notifier().move(1, 1);
      await notifier().move(7, 0);
      await notifier().move(-1, 0);
      expect(identical(playlists(), before), isTrue);
    });

    test('an imported playlist is added whole, its notes with it', () async {
      await saveDrills(2);
      final added = await notifier().addFilled(
        name: 'Match day',
        notes: 'Bring 60 rounds.',
        drillIds: [2, 1],
        autoPlay: false,
        breakSeconds: 30,
      );
      expect(added.notes, 'Bring 60 rounds.');
      final stored = persisted().single;
      expect(stored.notes, 'Bring 60 rounds.');
      expect(stored.drillIds, [2, 1]);
      expect(stored.autoPlay, isFalse);
    });

    test('delete removes only that playlist', () async {
      final a = await notifier().add('A');
      await notifier().add('B');
      await notifier().delete(a!.id);
      expect(persisted().single.name, 'B');
    });

    test('playlists are back after a restart', () async {
      await saveDrills(2);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 2);
      await notifier().setBreakSeconds(p.id, 30);

      container.dispose();
      container = open();
      final loaded = playlists().single;
      expect(loaded.name, 'A');
      expect(loaded.drillIds, [2]);
      expect(loaded.breakSeconds, 30);
    });
  });

  group('playlists and their drills', () {
    test('countWith counts the playlists, not the entries (#131)', () async {
      final a = await notifier().add('Warm-up');
      final b = await notifier().add('Match day');
      await notifier().add('Empty');
      for (final (playlist, drill) in [(a, 1), (a, 2), (a, 1), (b, 1)]) {
        await notifier().addDrill(playlist!.id, drill);
      }
      expect([1, 2, 3].map(notifier().countWith), [2, 1, 0]);
    });

    test('deleting a drill takes it out of every playlist', () async {
      await saveDrills(3);
      final a = await notifier().add('A');
      final b = await notifier().add('B');
      for (final id in [1, 2, 1, 3]) {
        await notifier().addDrill(a!.id, id);
      }
      await notifier().addDrill(b!.id, 2);

      await drills().delete(1);

      expect(playlists()[0].drillIds, [2, 3]);
      expect(playlists()[1].drillIds, [2]);
      expect(persisted()[0].drillIds, [2, 3]);
    });

    test('so a drill saved later under the freed id is not in the playlist',
        () async {
      await saveDrills(2);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 2);

      await drills().delete(2);
      await drills().add('Newcomer', _par);

      expect(container.read(customDrillsProvider).last.id, 2);
      expect(playlists().single.drillIds, isEmpty);
    });

    test('the cascade also works when the playlists were never loaded',
        () async {
      final service = SettingsService(prefs);
      await service.saveDrills([
        CustomDrill(id: 1, name: 'One', config: _par),
        CustomDrill(id: 2, name: 'Two', config: _par),
      ]);
      await service.savePlaylists(const [
        DrillPlaylist(id: 1, name: 'A', drillIds: [1, 2]),
      ]);
      container.dispose();
      container = open();

      await drills().delete(1);
      expect(persisted().single.drillIds, [2]);
    });
  });

  group('reset and delete all', () {
    test('"Reset settings only" keeps the playlists', () async {
      await saveDrills(1);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 1);

      await container.read(settingsProvider.notifier).reset();
      container.invalidate(customDrillsProvider);
      container.invalidate(drillPlaylistsProvider);

      expect(playlists().single.name, 'A');
      expect(playlists().single.drillIds, [1]);
    });

    test('"Delete all data and settings" removes them', () async {
      await saveDrills(1);
      final p = await notifier().add('A');
      await notifier().addDrill(p!.id, 1);

      expect(
          await container.read(settingsProvider.notifier).deleteAll(), isTrue);
      container.invalidate(customDrillsProvider);
      container.invalidate(drillPlaylistsProvider);

      expect(playlists(), isEmpty);
      expect(prefs.getKeys(), isEmpty);
    });
  });
}
