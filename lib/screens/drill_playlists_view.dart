// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_playlists_provider.dart';
import '../providers/playlist_player_provider.dart';
import '../widgets/empty_state.dart';
import '../widgets/hold_to_move_list.dart';
import '../widgets/playlist_tile.dart';
import 'drill_playlist_flows.dart';

/// The Playlists side of the Drills tab (issue #89): tap a playlist to open
/// it, or its button to play it; hold it to move it to another place in the
/// list (issue #108).
class DrillPlaylistsView extends ConsumerWidget {
  const DrillPlaylistsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(drillPlaylistsProvider);
    final drills = ref.watch(customDrillsProvider);
    final playingId =
        ref.watch(playlistPlayerProvider.select((s) => s?.playlistId));
    if (playlists.isEmpty) {
      return EmptyState(
        icon: Icons.playlist_play,
        message: context.tr('playlists.empty'),
        actionIcon: Icons.playlist_add,
        actionLabel: context.tr('playlists.new'),
        onAction: () => createPlaylist(context, ref),
      );
    }
    return HoldToMoveList(
      itemCount: playlists.length,
      onMove: ref.read(drillPlaylistsProvider.notifier).move,
      itemBuilder: (context, index) {
        final p = playlists[index];
        return HoldToMoveRow(
          key: ValueKey(p.id),
          index: index,
          child: PlaylistTile(
            playlist: p,
            playing: p.id == playingId,
            onTap: () => openPlaylist(context, p.id),
            onPlay:
                p.canPlay(drills) ? () => playPlaylist(context, ref, p) : null,
          ),
        );
      },
    );
  }
}
