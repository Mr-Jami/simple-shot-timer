// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/custom_drill.dart';
import '../models/drill_playlist.dart';
import '../utils/reorder.dart';
import 'providers.dart';

/// Playlists of saved drills (issue #89), in the order the user has put
/// them in: a new one goes to the end, and [move] takes one elsewhere
/// (issue #108). State is updated before the prefs write completes, as in
/// `CustomDrillsNotifier`. That notifier calls [removeDrill] when a drill
/// is deleted, so the drill leaves every playlist with it.
class DrillPlaylistsNotifier extends Notifier<List<DrillPlaylist>> {
  @override
  List<DrillPlaylist> build() =>
      ref.read(settingsServiceProvider).loadPlaylists();

  Future<void> _persist(List<DrillPlaylist> next) async {
    state = next;
    await ref.read(settingsServiceProvider).savePlaylists(next);
  }

  Future<void> _update(
    int id,
    DrillPlaylist Function(DrillPlaylist) change,
  ) =>
      _persist([for (final p in state) p.id == id ? change(p) : p]);

  int get _nextId => state.fold(0, (max, p) => math.max(max, p.id)) + 1;

  /// First playlist named [name] (trimmed, case-insensitive), or null.
  /// [excludeId] lets a rename ignore the playlist being renamed.
  DrillPlaylist? findByName(String name, {int? excludeId}) {
    for (final p in state) {
      if (p.id != excludeId && CustomDrill.sameName(p.name, name)) return p;
    }
    return null;
  }

  /// How many playlists have the drill, however often it is in each.
  int countWith(int drillId) =>
      state.where((p) => p.drillIds.contains(drillId)).length;

  /// Appends an empty playlist under the normalized [name] and returns it,
  /// or null for a blank name.
  Future<DrillPlaylist?> add(String name) async {
    final normalized = CustomDrill.normalizeName(name);
    if (normalized.isEmpty) return null;
    final playlist = DrillPlaylist(id: _nextId, name: normalized);
    await _persist([...state, playlist]);
    return playlist;
  }

  /// Appends a playlist that has its notes, drills and settings from the
  /// start, in one write: an imported one (issue #92). The drills behind
  /// [drillIds] are saved by then.
  Future<DrillPlaylist> addFilled({
    required String name,
    required String notes,
    required List<int> drillIds,
    required bool autoPlay,
    required int breakSeconds,
  }) async {
    final playlist = DrillPlaylist(
      id: _nextId,
      name: name,
      notes: DrillPlaylist.normalizeNotes(notes),
      drillIds: [...drillIds.take(DrillPlaylist.maxDrills)],
      autoPlay: autoPlay,
      breakSeconds: breakSeconds.clamp(0, DrillPlaylist.maxBreakSeconds),
    );
    await _persist([...state, playlist]);
    return playlist;
  }

  Future<void> rename(int id, String name) async {
    final normalized = CustomDrill.normalizeName(name);
    if (normalized.isEmpty) return;
    await _update(id, (p) => p.copyWith(name: normalized));
  }

  /// Stores [notes] as the playlist's notes ([DrillPlaylist.normalizeNotes]);
  /// empty ones take the notes away (issue #108).
  Future<void> setNotes(int id, String notes) => _update(
        id,
        (p) => p.copyWith(notes: DrillPlaylist.normalizeNotes(notes)),
      );

  Future<void> delete(int id) => _persist([
        for (final p in state)
          if (p.id != id) p
      ]);

  /// Moves the playlist at [from] to [to], the position it has afterwards
  /// (issue #108). Nothing is written when that changes nothing.
  Future<void> move(int from, int to) async {
    final next = moved(state, from, to);
    if (!identical(next, state)) await _persist(next);
  }

  Future<void> setAutoPlay(int id, bool autoPlay) =>
      _update(id, (p) => p.copyWith(autoPlay: autoPlay));

  Future<void> setBreakSeconds(int id, int seconds) => _update(
        id,
        (p) => p.copyWith(
          breakSeconds: seconds.clamp(0, DrillPlaylist.maxBreakSeconds),
        ),
      );

  /// Appends the drill to the end of the playlist; a full playlist stays as
  /// it is. The caller offers only drills that can be played.
  Future<void> addDrill(int id, int drillId) => _update(
        id,
        (p) => p.isFull ? p : p.copyWith(drillIds: [...p.drillIds, drillId]),
      );

  /// Removes the entry at [index]. By position, since a drill can be in the
  /// list more than once.
  Future<void> removeDrillAt(int id, int index) => _update(id, (p) {
        if (index < 0 || index >= p.drillIds.length) return p;
        return p.copyWith(drillIds: [...p.drillIds]..removeAt(index));
      });

  /// Moves the entry at [from] to [to], the position it has afterwards.
  Future<void> moveDrill(int id, int from, int to) =>
      _update(id, (p) => p.copyWith(drillIds: moved(p.drillIds, from, to)));

  /// Takes a deleted drill out of every playlist. Nothing is written when
  /// no playlist had it.
  Future<void> removeDrill(int drillId) async {
    if (!state.any((p) => p.drillIds.contains(drillId))) return;
    await _persist([
      for (final p in state)
        p.copyWith(drillIds: [
          for (final id in p.drillIds)
            if (id != drillId) id,
        ]),
    ]);
  }
}

final drillPlaylistsProvider =
    NotifierProvider<DrillPlaylistsNotifier, List<DrillPlaylist>>(
  DrillPlaylistsNotifier.new,
);

/// The playlist with the given id, or null once it is deleted.
final drillPlaylistProvider = Provider.family<DrillPlaylist?, int>((ref, id) {
  for (final p in ref.watch(drillPlaylistsProvider)) {
    if (p.id == id) return p;
  }
  return null;
});
