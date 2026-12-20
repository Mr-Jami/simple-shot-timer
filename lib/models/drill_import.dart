// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

import 'custom_drill.dart';
import 'drill_code.dart';
import 'drill_config.dart';
import 'drill_playlist.dart';
import 'shared_item.dart';
import 'shared_notes.dart';

/// One drill of an import, and what saving does with it.
class PlannedDrill {
  const PlannedDrill({
    required this.name,
    required this.config,
    this.existingId,
  });

  /// The name it has once saved: the shared one, or that with a number
  /// behind it when another drill has the name already.
  final String name;
  final DrillConfig config;

  /// The saved drill that is this very drill, by name and by what it runs.
  /// Nothing is added for it.
  final int? existingId;

  bool get isNew => existingId == null;
}

/// What saving a shared drill or playlist would do, worked out against what
/// is saved now (issue #92). The preview shows it and Save carries it out.
///
/// An import only ever adds. A drill or playlist that is there already is
/// left alone and said to be there; one that only shares a name with a
/// saved one is added under a name of its own. Nothing is replaced.
sealed class ImportPlan {
  const ImportPlan({
    required this.sharedName,
    required this.name,
    required this.alreadySaved,
    required this.noRoom,
  });

  /// Most saved drills and playlists an import fills the lists to. Both are
  /// read whole at every start of the app, and a link costs nothing to
  /// make: without an end, enough of them would slow every start.
  static const int maxSavedDrills = 500;
  static const int maxSavedPlaylists = 100;

  /// The name it was shared under.
  final String sharedName;

  /// The name it gets, or has, on this phone.
  final String name;

  /// It is saved already, exactly as shared: there is nothing to add.
  final bool alreadySaved;

  /// Saving it would go over [maxSavedDrills] or [maxSavedPlaylists].
  /// Never true of one that is [alreadySaved].
  final bool noRoom;

  bool get renamed => name != sharedName;

  /// Whether Save has anything to do, and may do it.
  bool get canAdd => !alreadySaved && !noRoom;

  /// The plan for [item] given the saved [drills] and [playlists].
  static ImportPlan of(
    SharedItem item, {
    required List<CustomDrill> drills,
    required List<DrillPlaylist> playlists,
  }) {
    final planner = _DrillPlanner(drills);
    switch (item) {
      case SharedDrill():
        final drill = planner.plan(item);
        return DrillImportPlan(
          sharedName: item.name,
          drill: drill,
          noRoom: drill.isNew && drills.length >= maxSavedDrills,
        );
      case SharedPlaylist():
        final planned = [for (final d in item.drills) planner.plan(d)];
        final same = _savedAs(item, planned, drills, playlists);
        final added = planned.where((d) => d.isNew).toSet().length;
        return PlaylistImportPlan(
          sharedName: item.name,
          name: same?.name ??
              _freeName(item.name, {for (final p in playlists) _key(p.name)}),
          notes: item.notes,
          autoPlay: item.autoPlay,
          breakSeconds: item.breakSeconds,
          drills: planned,
          alreadySaved: same != null,
          noRoom: same == null &&
              (playlists.length >= maxSavedPlaylists ||
                  drills.length + added > maxSavedDrills),
        );
    }
  }

  /// The saved playlist that is [shared]: same name, same notes, same way
  /// of moving on and the same drills in the same order.
  static DrillPlaylist? _savedAs(
    SharedPlaylist shared,
    List<PlannedDrill> planned,
    List<CustomDrill> drills,
    List<DrillPlaylist> playlists,
  ) {
    if (planned.any((d) => d.isNew)) return null;
    final ids = [for (final d in planned) d.existingId!];
    for (final p in playlists) {
      if (_savedUnder(p.name, shared.name) &&
          // As they would travel: a shared playlist carries just that.
          SharedNotes.clean(p.notes) == shared.notes &&
          p.autoPlay == shared.autoPlay &&
          p.breakSeconds == shared.breakSeconds &&
          // What it would run, as a shared playlist carries just that.
          listEquals([for (final d in p.playableFrom(drills)) d.id], ids)) {
        return p;
      }
    }
    return null;
  }
}

final class DrillImportPlan extends ImportPlan {
  DrillImportPlan({
    required super.sharedName,
    required this.drill,
    required super.noRoom,
  }) : super(name: drill.name, alreadySaved: !drill.isNew);

  final PlannedDrill drill;
}

final class PlaylistImportPlan extends ImportPlan {
  const PlaylistImportPlan({
    required super.sharedName,
    required super.name,
    required super.alreadySaved,
    required super.noRoom,
    required this.notes,
    required this.autoPlay,
    required this.breakSeconds,
    required this.drills,
  });

  /// The notes it was shared with, or empty for none.
  final String notes;
  final bool autoPlay;
  final int breakSeconds;

  /// In the order they run. A drill that is in the playlist twice is the
  /// same object twice.
  final List<PlannedDrill> drills;

  /// The drills saving adds, each once.
  List<PlannedDrill> get newDrills {
    final seen = <PlannedDrill>{};
    return [
      for (final d in drills)
        if (d.isNew && seen.add(d)) d,
    ];
  }
}

/// Plans the drills of one import against the saved ones, so that a drill
/// shared twice in a playlist becomes one drill, and two new drills never
/// get the same name.
class _DrillPlanner {
  _DrillPlanner(this._saved) : _taken = {for (final d in _saved) _key(d.name)};

  final List<CustomDrill> _saved;
  final Set<String> _taken;
  final _planned = <String, PlannedDrill>{};

  PlannedDrill plan(SharedDrill shared) {
    // What the drill runs, as its code spells it: the sensitivity and the
    // fields its mode does not use are no part of that.
    final runs = DrillCode.spec(shared.config);
    final identity = '${_key(shared.name)}\n$runs';
    final earlier = _planned[identity];
    if (earlier != null) return earlier;
    // The drill under its own name first, then under a numbered one.
    for (final exact in [true, false]) {
      for (final d in _saved) {
        if (CustomDrill.sameName(d.name, shared.name) == exact &&
            _savedUnder(d.name, shared.name) &&
            DrillCode.spec(d.config) == runs) {
          return _planned[identity] =
              PlannedDrill(name: d.name, config: d.config, existingId: d.id);
        }
      }
    }
    final name = _freeName(shared.name, _taken);
    _taken.add(_key(name));
    return _planned[identity] = PlannedDrill(name: name, config: shared.config);
  }
}

/// Names are compared as [CustomDrill.sameName] does.
String _key(String name) => CustomDrill.normalizeName(name).toLowerCase();

/// [name], or with the first number behind it that makes it a name not in
/// [taken]: "Bill Drill (2)".
String _freeName(String name, Set<String> taken) {
  if (!taken.contains(_key(name))) return name;
  for (var n = 2;; n++) {
    final candidate = _numbered(name, n);
    if (!taken.contains(_key(candidate))) return candidate;
  }
}

/// [name] with the number [n] behind it. A long name gives up its end to
/// the number.
String _numbered(String name, int n) {
  final suffix = ' ($n)';
  final stem = name.characters
      .take(CustomDrill.maxNameLength - suffix.length)
      .toString()
      .trimRight();
  return '$stem$suffix';
}

final _number = RegExp(r' \((\d{1,4})\)$');

/// Whether [saved] is a name that something shared as [shared] was saved
/// under: that name, or the numbered one an import gave it because the name
/// was taken. Without this, opening the same link again would add the same
/// drill once more, as "Bill Drill (3)".
bool _savedUnder(String saved, String shared) {
  if (CustomDrill.sameName(saved, shared)) return true;
  final number = _number.firstMatch(saved)?[1];
  if (number == null) return false;
  final n = int.parse(number);
  return n >= 2 && _key(saved) == _key(_numbered(shared, n));
}
