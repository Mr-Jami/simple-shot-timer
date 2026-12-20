// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../models/drill_playlist.dart';
import '../providers/drill_playlists_provider.dart';
import '../providers/playlist_player_provider.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/drill_name_dialog.dart';
import 'custom_drill_flows.dart';
import 'drill_playlist_screen.dart';
import 'playlist_notes_screen.dart';

// User flows around playlists (issue #89), under the rules of
// custom_drill_flows.dart: each flow reads its notifiers before the first
// await, and one that uses the context after a dialog checks `mounted`.

/// Prompts for a name, creates an empty playlist under it and opens it, so
/// the user goes straight on to adding drills. A name another playlist has
/// is rejected inline.
Future<void> createPlaylist(BuildContext context, WidgetRef ref) async {
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final taken = context.tr('playlists.nameExists');
  final name = await showDrillNameDialog(
    context,
    title: context.tr('playlists.new'),
    confirmLabel: context.tr('common.add'),
    fieldLabel: context.tr('playlists.nameLabel'),
    validate: (candidate) =>
        playlists.findByName(candidate) == null ? null : taken,
  );
  if (name == null) return;
  final playlist = await playlists.add(name);
  if (playlist == null || !context.mounted) return;
  await openPlaylist(context, playlist.id);
}

/// Pushes the page that shows and edits the playlist.
Future<void> openPlaylist(BuildContext context, int playlistId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DrillPlaylistScreen(playlistId: playlistId),
      ),
    );

/// Prompts for a new name; a name another playlist has is rejected inline.
Future<void> renamePlaylist(
  BuildContext context,
  WidgetRef ref,
  DrillPlaylist playlist,
) async {
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final taken = context.tr('playlists.nameExists');
  final name = await showDrillNameDialog(
    context,
    title: context.tr('playlists.renameTitle'),
    confirmLabel: context.tr('common.rename'),
    fieldLabel: context.tr('playlists.nameLabel'),
    initial: playlist.name,
    validate: (candidate) =>
        playlists.findByName(candidate, excludeId: playlist.id) == null
            ? null
            : taken,
  );
  if (name == null) return;
  await playlists.rename(playlist.id, name);
}

/// Opens the playlist's notes for writing (issue #108) and stores what
/// Save hands back; saving an empty page takes the notes away. Closing the
/// page any other way changes nothing.
Future<void> editPlaylistNotes(
  BuildContext context,
  WidgetRef ref,
  DrillPlaylist playlist,
) async {
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final notes = await Navigator.of(context).push(
    MaterialPageRoute<String>(
      // A page to finish or to close, not one step deeper into the
      // playlist: it gets a close button where Back would be.
      fullscreenDialog: true,
      builder: (_) => PlaylistNotesScreen(initial: playlist.notes),
    ),
  );
  if (notes == null) return;
  await playlists.setNotes(playlist.id, notes);
}

/// The New drill row of a playlist's Add drill sheet (issue #107): makes a
/// drill in the drill editor and puts it at the end of the playlist. The
/// sheet is still open underneath and shows the drill as added. Answers
/// with the drill, or null if the editor was closed without saving.
Future<CustomDrill?> createDrillInPlaylist(
  BuildContext context,
  WidgetRef ref,
  int playlistId,
) async {
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final drill = await createDrill(context, ref, forPlaylist: true);
  if (drill != null) await playlists.addDrill(playlistId, drill.id);
  return drill;
}

/// Deletes the playlist after confirmation; its drills stay saved. True
/// when it is gone.
Future<bool> deletePlaylist(
  BuildContext context,
  WidgetRef ref,
  DrillPlaylist playlist,
) async {
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final confirmed = await confirmDialog(
    context,
    title: context.tr('playlists.deleteTitle'),
    body: context.tr('playlists.deleteBody', args: {'name': playlist.name}),
    confirmLabel: context.tr('common.delete'),
  );
  if (!confirmed) return false;
  await playlists.delete(playlist.id);
  return true;
}

/// Starts playing the playlist and goes back to the tabs. The shell shows
/// the Timer tab for a playlist that starts, where START runs its first
/// drill.
void playPlaylist(BuildContext context, WidgetRef ref, DrillPlaylist playlist) {
  if (!ref.read(playlistPlayerProvider.notifier).play(playlist)) return;
  Navigator.of(context).popUntil((route) => route.isFirst);
}
