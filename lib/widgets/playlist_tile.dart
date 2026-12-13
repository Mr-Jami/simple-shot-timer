// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_playlist.dart';

/// One playlist as a list row on the Drills tab (issue #89): name, a line
/// on what is in it, and a button that plays it. Tapping the row opens the
/// playlist.
class PlaylistTile extends StatelessWidget {
  const PlaylistTile({
    super.key,
    required this.playlist,
    required this.playing,
    required this.onTap,
    required this.onPlay,
  });

  final DrillPlaylist playlist;

  /// Whether this is the playlist the Timer tab is playing.
  final bool playing;

  final VoidCallback onTap;

  /// Null when the playlist has nothing to play yet.
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(
        playing ? Icons.play_circle : Icons.playlist_play,
        color: playing ? theme.colorScheme.primary : null,
      ),
      title: Text(
        playlist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(playlist.summary(context)),
      selected: playing,
      trailing: IconButton.filledTonal(
        tooltip: context.tr('playlists.playTooltip'),
        icon: const Icon(Icons.play_arrow),
        onPressed: onPlay,
      ),
      onTap: onTap,
    );
  }
}
