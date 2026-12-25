// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../utils/reorder.dart';
import 'drill_playlists_provider.dart';
import 'providers.dart';
import 'settings_provider.dart';

/// Saved custom drills (issue #24), in the order the user has put them in:
/// a new one goes to the end, and [move] takes one elsewhere (issue #108).
/// State is updated before the prefs write completes, mirroring
/// [SettingsNotifier.update].
class CustomDrillsNotifier extends Notifier<List<CustomDrill>> {
  @override
  List<CustomDrill> build() => ref.read(settingsServiceProvider).loadDrills();

  Future<void> _persist(List<CustomDrill> next) async {
    state = next;
    await ref.read(settingsServiceProvider).saveDrills(next);
  }

  int get _nextId => state.fold(0, (max, d) => math.max(max, d.id)) + 1;

  /// First drill named [name] (trimmed, case-insensitive), or null.
  /// [excludeId] leaves out the drill that is being edited, which may keep
  /// its name.
  CustomDrill? findByName(String name, {int? excludeId}) {
    for (final d in state) {
      if (d.id != excludeId && CustomDrill.sameName(d.name, name)) return d;
    }
    return null;
  }

  /// Appends a new drill under the normalized [name] and returns it with
  /// its id, which is what a playlist refers to it by. A blank name is
  /// ignored rather than stored (the decoder would drop it anyway), and the
  /// answer is null.
  Future<CustomDrill?> add(String name, DrillConfig config) async {
    final normalized = CustomDrill.normalizeName(name);
    if (normalized.isEmpty) return null;
    final drill = CustomDrill(id: _nextId, name: normalized, config: config);
    await _persist([...state, drill]);
    return drill;
  }

  /// Appends several drills in one write and returns them with their ids,
  /// in the order given: the drills of an imported playlist (issue #92),
  /// which then refers to them. Names are taken as they are; the caller has
  /// checked them.
  Future<List<CustomDrill>> addAll(
    List<({String name, DrillConfig config})> drills,
  ) async {
    if (drills.isEmpty) return const [];
    final first = _nextId;
    final added = [
      for (final (i, d) in drills.indexed)
        CustomDrill(id: first + i, name: d.name, config: d.config),
    ];
    await _persist([...state, ...added]);
    return added;
  }

  /// Stores what the drill editor hands back for a saved drill (issue
  /// #107): its name and its configuration, in one write. Id and position
  /// stay, so the playlists that run the drill keep it. A blank name changes
  /// nothing.
  Future<void> edit(
    int id, {
    required String name,
    required DrillConfig config,
  }) async {
    final normalized = CustomDrill.normalizeName(name);
    if (normalized.isEmpty) return;
    await _persist([
      for (final d in state)
        d.id == id ? d.copyWith(name: normalized, config: config) : d,
    ]);
  }

  /// Moves the drill at [from] to [to], the position it has afterwards
  /// (issue #108). Playlists refer to drills by id, so none of them
  /// changes. Nothing is written when the move changes nothing.
  Future<void> move(int from, int to) async {
    final next = moved(state, from, to);
    if (!identical(next, state)) await _persist(next);
  }

  /// Deletes the drill, takes it out of every playlist and forgets that it
  /// was applied. Ids are handed out again once the highest one is gone, so
  /// a playlist that kept the id would play whichever drill gets it next,
  /// and settings that kept it would show that drill as the applied one.
  /// Both are written first for the same reason: an app that dies in between
  /// leaves a drill that is in no playlist, not a playlist with a dead id.
  Future<void> delete(int id) async {
    await ref.read(drillPlaylistsProvider.notifier).removeDrill(id);
    await ref.read(settingsProvider.notifier).forgetDrill(id);
    await _persist([for (final d in state) if (d.id != id) d]);
  }
}

final customDrillsProvider =
    NotifierProvider<CustomDrillsNotifier, List<CustomDrill>>(
  CustomDrillsNotifier.new,
);

/// The saved drill whose configuration equals the current settings, or null
/// once the user tweaks any drill value (or has saved nothing).
///
/// When several drills share that configuration, it is the one that was
/// applied last (issue #112). If none of them was, because the values were
/// set by hand or the applied drill was edited or deleted since, it is the
/// one saved first, which has the lowest id. Unlike the upper one in the
/// list, it stays the same when a drill is moved.
final activeDrillProvider = Provider<CustomDrill?>((ref) {
  final (current, appliedId) = ref.watch(
    settingsProvider.select((s) => (DrillConfig.fromSettings(s), s.drillId)),
  );
  CustomDrill? first;
  for (final d in ref.watch(customDrillsProvider)) {
    if (d.config != current) continue;
    if (d.id == appliedId) return d;
    if (first == null || d.id < first.id) first = d;
  }
  return first;
});
