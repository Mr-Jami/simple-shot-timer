// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/drill_import.dart';
import '../models/shared_item.dart';
import 'custom_drills_provider.dart';
import 'drill_playlists_provider.dart';

/// Saves a shared drill or playlist (issue #92). It adds to the saved
/// drills and playlists and touches nothing else: no setting changes, no
/// saved drill is replaced, nothing is loaded into the timer and nothing
/// starts.
class DrillImporter {
  DrillImporter(this._ref);

  final Ref _ref;

  /// Saves [item] and returns what that came to. The plan is made anew
  /// here, against what is saved at this moment, not taken from a preview
  /// that may be older. One without [ImportPlan.canAdd] is returned with
  /// nothing written.
  Future<ImportPlan> save(SharedItem item) async {
    final drills = _ref.read(customDrillsProvider.notifier);
    final playlists = _ref.read(drillPlaylistsProvider.notifier);
    final plan = ImportPlan.of(
      item,
      drills: _ref.read(customDrillsProvider),
      playlists: _ref.read(drillPlaylistsProvider),
    );
    if (!plan.canAdd) return plan;
    switch (plan) {
      case DrillImportPlan(:final drill):
        await drills.addAll([(name: drill.name, config: drill.config)]);
      case PlaylistImportPlan():
        // The drills first: an app that dies between the two writes leaves
        // drills that are in no playlist, not a playlist of drills that do
        // not exist.
        final added = plan.newDrills;
        final saved = await drills.addAll([
          for (final d in added) (name: d.name, config: d.config),
        ]);
        final ids = {
          for (final (i, d) in added.indexed) d: saved[i].id,
        };
        await playlists.addFilled(
          name: plan.name,
          notes: plan.notes,
          drillIds: [for (final d in plan.drills) d.existingId ?? ids[d]!],
          autoPlay: plan.autoPlay,
          breakSeconds: plan.breakSeconds,
        );
    }
    return plan;
  }
}

final drillImporterProvider = Provider<DrillImporter>(DrillImporter.new);
