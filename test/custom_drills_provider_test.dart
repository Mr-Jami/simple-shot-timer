// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

final _par = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  parDurationMs: 2500,
  parRepeatCount: 3,
));
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  stageDurationMs: 45000,
));

/// The default drill with only the sensitivity changed (issue #68).
final _quiet =
    DrillConfig.fromSettings(const AppSettings(sensitivityPercent: 40));

/// A drill to apply where it does not matter that it is not saved.
CustomDrill _drill(DrillConfig config) =>
    CustomDrill(id: 7, name: 'Drill', config: config);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
  });

  tearDown(() => container.dispose());

  CustomDrillsNotifier notifier() =>
      container.read(customDrillsProvider.notifier);
  List<CustomDrill> drills() => container.read(customDrillsProvider);
  List<CustomDrill> persisted() => SettingsService(prefs).loadDrills();
  SettingsNotifier settings() => container.read(settingsProvider.notifier);
  CustomDrill named(String name) => drills().singleWhere((d) => d.name == name);
  String? active() => container.read(activeDrillProvider)?.name;

  group('CustomDrillsNotifier', () {
    test('starts empty', () {
      expect(drills(), isEmpty);
    });

    test('loads what was persisted before', () async {
      await SettingsService(prefs).saveDrills([
        CustomDrill(id: 4, name: 'Earlier', config: _par),
      ]);
      expect(drills().single.name, 'Earlier');
    });

    test('add appends at the end with increasing ids and persists', () async {
      // It answers with the drill as stored: a playlist needs its id.
      final first = await notifier().add('Par', _par);
      final second = await notifier().add(' Stage ', _stage);
      expect(first, isNotNull);
      expect(identical(first, drills().first), isTrue);
      expect((second!.id, second.name, second.config), (2, 'Stage', _stage));
      expect(drills().map((d) => d.id), [1, 2]);
      expect(drills().map((d) => d.name), ['Par', 'Stage']);
      expect(persisted().map((d) => d.id), [1, 2]);
      expect(persisted().last.config, _stage);
    });

    test('add normalizes the name and ignores a blank one', () async {
      expect(await notifier().add('   ', _par), isNull);
      expect(drills(), isEmpty);
      await notifier().add('  Bill   Drill ', _par);
      expect(drills().single.name, 'Bill Drill');
    });

    test('ids keep increasing after a delete', () async {
      await notifier().add('A', _par);
      await notifier().add('B', _stage);
      await notifier().delete(1);
      await notifier().add('C', _par);
      expect(drills().map((d) => d.id), [2, 3]);
    });

    test(
        'move puts a drill where it is told to and changes no playlist '
        '(#108)', () async {
      for (final name in ['A', 'B', 'C']) {
        await notifier().add(name, _par);
      }
      final playlists = container.read(drillPlaylistsProvider.notifier);
      final list = await playlists.add('List');
      await playlists.addDrill(list!.id, 3);
      await playlists.addDrill(list.id, 1);

      await notifier().move(2, 0);
      expect(drills().map((d) => d.name), ['C', 'A', 'B']);
      expect(persisted().map((d) => d.id), [3, 1, 2]);
      await notifier().move(0, 1);
      expect(persisted().map((d) => d.name), ['A', 'C', 'B']);
      // A playlist goes by ids, so it runs what it ran.
      expect(container.read(drillPlaylistsProvider).single.drillIds, [3, 1]);

      // A drill saved now still goes to the end, under the next id.
      await notifier().add('D', _stage);
      expect(persisted().map((d) => d.name), ['A', 'C', 'B', 'D']);
      expect(persisted().last.id, 4);
    });

    test('a move that changes nothing writes nothing', () async {
      await notifier().add('A', _par);
      await notifier().add('B', _stage);
      final before = drills();
      await notifier().move(1, 1);
      await notifier().move(9, 0);
      await notifier().move(-1, 1);
      expect(identical(drills(), before), isTrue);
    });

    test('findByName ignores case and whitespace and honours excludeId',
        () async {
      await notifier().add('Bill Drill', _par);
      final bill = drills().single;
      expect(notifier().findByName(' bill  drill ')?.id, bill.id);
      expect(notifier().findByName('Bill Drill', excludeId: bill.id), isNull);
      expect(notifier().findByName('Other'), isNull);
    });

    test(
        'edit stores name and configuration in one write, keeping id and '
        'position (#107)', () async {
      await notifier().add('First', _par);
      await notifier().add('Second', _stage);
      final first = drills().first;
      var writes = 0;
      final sub = container.listen(customDrillsProvider, (_, __) => writes++);
      addTearDown(sub.close);

      await notifier().edit(first.id, name: '  New  Name ', config: _stage);
      expect(writes, 1);
      expect(drills().map((d) => d.id), [first.id, 2]);
      expect(drills().first.name, 'New Name');
      expect(drills().first.config, _stage);
      expect(persisted().first.name, 'New Name');
      expect(persisted().first.config, _stage);
      // The other drill is as it was.
      expect((drills().last.name, drills().last.config), ('Second', _stage));
    });

    test('edit takes a new name alone, or a new configuration alone',
        () async {
      await notifier().add('Old', _par);
      final id = drills().single.id;
      await notifier().edit(id, name: 'New', config: _par);
      expect((drills().single.name, drills().single.config), ('New', _par));
      await notifier().edit(id, name: 'New', config: _quiet);
      expect((persisted().single.name, persisted().single.config),
          ('New', _quiet));
    });

    test('edit ignores a blank name and a drill that is not there', () async {
      await notifier().add('Keep', _par);
      await notifier().edit(drills().single.id, name: ' ', config: _stage);
      await notifier().edit(99, name: 'Other', config: _stage);
      expect((drills().single.name, drills().single.config), ('Keep', _par));
      expect(persisted().single.config, _par);
    });

    test('delete drops the drill and persists', () async {
      await notifier().add('A', _par);
      await notifier().add('B', _stage);
      await notifier().delete(drills().first.id);
      expect(drills().map((d) => d.name), ['B']);
      expect(persisted().map((d) => d.name), ['B']);
    });
  });

  group('SettingsNotifier.applyDrill', () {
    test('changes only the drill fields and persists them', () async {
      await settings().update(
        (s) => s.copyWith(beepVolume: 0.2, echoFilterMs: 150),
      );
      await settings().applyDrill(_drill(_par));

      final s = container.read(settingsProvider);
      expect(DrillConfig.fromSettings(s), _par);
      expect(s.beepVolume, 0.2);
      expect(s.echoFilterMs, 150);

      final reloaded = SettingsService(prefs).load();
      expect(DrillConfig.fromSettings(reloaded), _par);
      expect(reloaded.beepVolume, 0.2);
    });

    test('sets the sensitivity the drill was saved with', () async {
      await settings().update((s) => s.copyWith(sensitivityPercent: 77));
      await settings().applyDrill(_drill(_quiet));

      expect(container.read(settingsProvider).sensitivityPercent, 40);
      expect(SettingsService(prefs).load().sensitivityPercent, 40);
    });

    test('stores which drill it was in the same step (#112)', () async {
      final seen = <(DrillConfig, int?)>[];
      final sub = container.listen(
        settingsProvider,
        (_, s) => seen.add((DrillConfig.fromSettings(s), s.drillId)),
      );
      addTearDown(sub.close);
      await settings().applyDrill(_drill(_par));
      expect(seen, [(_par, 7)]);
      expect(SettingsService(prefs).load().drillId, 7);
    });
  });

  group('SettingsNotifier.updateDrill (#107)', () {
    test('changes the drill by what it is told and persists it', () async {
      await settings().update((s) => s.copyWith(beepVolume: 0.2));
      await settings().applyDrill(_drill(_par));
      await settings().updateDrill((c) => c.copyWith(parRepeatCount: 5));

      final s = container.read(settingsProvider);
      expect(DrillConfig.fromSettings(s), _par.copyWith(parRepeatCount: 5));
      expect(s.beepVolume, 0.2);
      final reloaded = SettingsService(prefs).load();
      expect(reloaded.parRepeatCount, 5);
      expect(reloaded.beepVolume, 0.2);
    });

    test('a change made late is applied to the drill as it is by then',
        () async {
      await settings().applyDrill(_drill(_par));
      // A control that was built over the Par drill, such as the dialog a
      // number is typed into, reports its change after the drill has moved
      // on.
      DrillConfig typed(DrillConfig c) => c.copyWith(parDurationMs: 4000);
      await settings().applyDrill(_drill(_quiet));
      await settings().update((s) => s.copyWith(echoFilterMs: 150));
      await settings().updateDrill(typed);

      final s = container.read(settingsProvider);
      expect(DrillConfig.fromSettings(s), _quiet.copyWith(parDurationMs: 4000));
      expect(s.echoFilterMs, 150);
    });
  });

  group('SettingsNotifier reset vs deleteAll', () {
    test('reset restores defaults and keeps the drills', () async {
      await notifier().add('Par', _par);
      await settings().update((s) => s.copyWith(beepVolume: 0.2));

      await settings().reset();
      container.invalidate(customDrillsProvider);

      expect(container.read(settingsProvider).beepVolume,
          const AppSettings().beepVolume);
      expect(drills().map((d) => d.name), ['Par']);
    });

    test('deleteAll restores defaults and removes the drills', () async {
      await notifier().add('Par', _par);
      await settings().update((s) => s.copyWith(beepVolume: 0.2));

      expect(await settings().deleteAll(), isTrue);
      container.invalidate(customDrillsProvider);

      expect(container.read(settingsProvider).beepVolume,
          const AppSettings().beepVolume);
      expect(drills(), isEmpty);
      expect(prefs.getKeys(), isEmpty);
    });

    test('deleteAll reports a failed write and keeps the settings', () async {
      final failing = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        settingsServiceProvider.overrideWithValue(_FailingClear(prefs)),
      ]);
      addTearDown(failing.dispose);
      final notifier = failing.read(settingsProvider.notifier);
      await notifier.update((s) => s.copyWith(beepVolume: 0.2));

      expect(await notifier.deleteAll(), isFalse);
      expect(failing.read(settingsProvider).beepVolume, 0.2);
    });
  });

  group('activeDrillProvider', () {
    test('is null without drills', () {
      expect(container.read(activeDrillProvider), isNull);
    });

    test('names the drill matching the current settings', () async {
      await notifier().add('Par', _par);
      expect(container.read(activeDrillProvider), isNull);
      // Also when the values were set by hand and no drill was applied.
      await settings().updateDrill((_) => _par);
      expect(container.read(activeDrillProvider)?.name, 'Par');
      await settings().applyDrill(drills().single);
      expect(container.read(activeDrillProvider)?.name, 'Par');
    });

    test('clears when a drill field changes, not when another setting does',
        () async {
      await notifier().add('Par', _par);
      await settings().applyDrill(drills().single);
      await settings().update((s) => s.copyWith(beepVolume: 0.1));
      expect(container.read(activeDrillProvider)?.name, 'Par');
      await settings().update((s) => s.copyWith(parRepeatCount: 4));
      expect(container.read(activeDrillProvider), isNull);
    });

    test('clears when the sensitivity changes, returns when it is set back',
        () async {
      await notifier().add('Dry fire', _quiet);
      await settings().applyDrill(drills().single);
      expect(container.read(activeDrillProvider)?.name, 'Dry fire');
      await settings().update((s) => s.copyWith(sensitivityPercent: 41));
      expect(container.read(activeDrillProvider), isNull);
      await settings().update((s) => s.copyWith(sensitivityPercent: 40));
      expect(container.read(activeDrillProvider)?.name, 'Dry fire');
    });

    test('tells apart two drills that differ only in sensitivity', () async {
      await notifier().add('Dry fire', _quiet);
      await notifier().add(
        'Range',
        DrillConfig.fromSettings(const AppSettings(sensitivityPercent: 12)),
      );
      await settings().update((s) => s.copyWith(sensitivityPercent: 12));
      expect(container.read(activeDrillProvider)?.name, 'Range');
    });

    test('follows a new name and a delete', () async {
      await notifier().add('Par', _par);
      await settings().applyDrill(drills().single);
      final id = drills().single.id;
      await notifier().edit(id, name: 'Renamed', config: _par);
      expect(container.read(activeDrillProvider)?.name, 'Renamed');
      await notifier().delete(id);
      expect(container.read(activeDrillProvider), isNull);
    });

    test(
        'a drill edited into another drill is no longer the active one, and '
        'the settings stay (#107)', () async {
      await notifier().add('Par', _par);
      await settings().applyDrill(drills().single);
      final before = container.read(settingsProvider);
      await notifier().edit(drills().single.id, name: 'Par', config: _stage);
      expect(container.read(activeDrillProvider), isNull);
      expect(identical(container.read(settingsProvider), before), isTrue);
      // Applied again, it is the active one once more.
      await settings().applyDrill(drills().single);
      expect(container.read(activeDrillProvider)?.name, 'Par');
    });
  });

  group('of drills with the same values (#112)', () {
    /// Three of them, saved in this order.
    setUp(() async {
      for (final name in ['One', 'Two', 'Three']) {
        await notifier().add(name, _stage);
      }
    });

    test('the one that was applied is active, wherever it stands', () async {
      for (final name in ['Two', 'Three', 'One']) {
        await settings().applyDrill(named(name));
        expect(active(), name);
      }
      await settings().applyDrill(named('Two'));
      await notifier().move(1, 0);
      expect(active(), 'Two');
      await notifier().move(0, 2);
      expect(active(), 'Two');
    });

    test('the applied one is still active after a restart', () async {
      await settings().applyDrill(named('Two'));
      final restarted = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(activeDrillProvider)?.name, 'Two');
    });

    test('the applied one is active again once its values are put back',
        () async {
      await notifier().add('Par', _par);
      await settings().applyDrill(named('Two'));
      await settings().updateDrill((c) => c.copyWith(stageDurationMs: 9000));
      expect(active(), isNull);
      // The values of another drill, set by hand: that one is active.
      await settings().updateDrill((_) => _par);
      expect(active(), 'Par');
      await settings().updateDrill((_) => _stage);
      expect(active(), 'Two');
    });

    test(
        'the one saved first is active when none was applied, wherever it '
        'stands', () async {
      await settings().updateDrill((_) => _stage);
      expect(active(), 'One');
      await notifier().move(0, 2);
      expect(drills().map((d) => d.name), ['Two', 'Three', 'One']);
      expect(active(), 'One');
    });

    test('a new one does not take over from the applied one', () async {
      await settings().applyDrill(named('Two'));
      await notifier().add('Four', _stage);
      expect(active(), 'Two');
    });

    test('the applied one stays active under a new name', () async {
      await settings().applyDrill(named('Two'));
      await notifier().edit(2, name: 'Zwei', config: _stage);
      expect(active(), 'Zwei');
    });

    test('another takes over once the applied one is edited into another drill',
        () async {
      await settings().applyDrill(named('Two'));
      await notifier().edit(2, name: 'Two', config: _par);
      expect(active(), 'One');
    });

    test(
        'another takes over once the applied one is deleted, and a drill '
        'that gets its id does not inherit the place', () async {
      await settings().applyDrill(named('Three'));
      await notifier().delete(3);
      expect(active(), 'One');
      expect(prefs.getInt('applied_drill_id'), isNull);

      final next = await notifier().add('New', _stage);
      expect(next!.id, 3, reason: 'the id is handed out again');
      expect(active(), 'One');
    });

    test('deleting another one leaves the applied one active', () async {
      await settings().applyDrill(named('Two'));
      final before = container.read(settingsProvider);
      await notifier().delete(1);
      expect(active(), 'Two');
      expect(identical(container.read(settingsProvider), before), isTrue);
    });

    test('a reset forgets which one was applied', () async {
      await notifier().add('Default', DrillConfig.defaults);
      await notifier().add('Same', DrillConfig.defaults);
      await settings().applyDrill(named('Same'));
      expect(active(), 'Same');
      await settings().reset();
      expect(active(), 'Default');
      expect(SettingsService(prefs).load().drillId, isNull);
    });
  });
}

/// A prefs store whose clear fails, as when the platform write is rejected.
class _FailingClear extends SettingsService {
  _FailingClear(super.prefs);

  @override
  Future<bool> clear() async => false;
}
