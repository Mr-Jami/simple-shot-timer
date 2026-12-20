// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../models/drill_playlist.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_playlists_provider.dart';
import '../utils/own_page.dart';
import '../utils/slider_units.dart';
import '../widgets/collapsible_text.dart';
import '../widgets/hold_to_move_list.dart';
import '../widgets/pill_button.dart';
import '../widgets/settings_slider.dart';
import '../widgets/settings_widgets.dart';
import 'drill_playlist_flows.dart';
import 'drill_share_flows.dart';

enum _PlaylistAction { rename, share, delete }

const _breakUnit = ScaledIntUnit(suffix: 's');

/// One playlist (issue #89): what its user wrote about it (issue #108), how
/// it moves from drill to drill, its drills in order, and PLAY. Every
/// change is saved as it is made, like a setting; only the notes are
/// written on a page of their own that has a Save.
class DrillPlaylistScreen extends ConsumerWidget {
  const DrillPlaylistScreen({super.key, required this.playlistId});

  final int playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlist = ref.watch(drillPlaylistProvider(playlistId));
    // Deleted from this page's own menu; the page is on its way out.
    if (playlist == null) return const Scaffold();
    final drills = ref.watch(customDrillsProvider);
    final notifier = ref.read(drillPlaylistsProvider.notifier);
    final byId = {for (final d in drills) d.id: d};
    final ids = playlist.drillIds;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name),
        actions: [
          PopupMenuButton<_PlaylistAction>(
            onSelected: (action) async {
              switch (action) {
                case _PlaylistAction.rename:
                  await renamePlaylist(context, ref, playlist);
                case _PlaylistAction.share:
                  await sharePlaylist(context, ref, playlist);
                case _PlaylistAction.delete:
                  final deleted = await deletePlaylist(context, ref, playlist);
                  if (deleted && context.mounted) closeOwnPage(context);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _PlaylistAction.rename,
                child: Text(context.tr('common.rename')),
              ),
              PopupMenuItem(
                value: _PlaylistAction.share,
                child: Text(context.tr('share.action')),
              ),
              PopupMenuItem(
                value: _PlaylistAction.delete,
                child: Text(
                  context.tr('common.delete'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: HoldToMoveList(
                header: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _NotesSection(
                      notes: playlist.notes,
                      onEdit: () => editPlaylistNotes(context, ref, playlist),
                    ),
                    SwitchListTile(
                      title: Text(context.tr('playlists.autoPlay')),
                      subtitle: Text(context.tr(
                        playlist.autoPlay
                            ? 'playlists.autoPlayOn'
                            : 'playlists.autoPlayOff',
                      )),
                      value: playlist.autoPlay,
                      onChanged: (v) => notifier.setAutoPlay(playlistId, v),
                    ),
                    if (playlist.autoPlay)
                      SettingsIntSlider(
                        label: context.tr('playlists.break'),
                        value: playlist.breakSeconds,
                        min: 0,
                        max: DrillPlaylist.maxBreakSeconds,
                        // Dragging settles on every fifth second, typing
                        // takes any.
                        step: 1,
                        magnet: 5,
                        unit: _breakUnit,
                        onChanged: (v) =>
                            notifier.setBreakSeconds(playlistId, v),
                      ),
                    // In the heading, so it is in view however long the
                    // list below gets.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: SettingsSection(context.tr('nav.drills')),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: TextButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(context.tr('playlists.addDrill')),
                            onPressed: playlist.isFull
                                ? null
                                : () => _showAddDrills(context, playlistId),
                          ),
                        ),
                      ],
                    ),
                    if (playlist.isFull)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: _FullNote(),
                      ),
                    if (ids.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Text(
                          context.tr('playlists.addHint'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                itemCount: ids.length,
                itemBuilder: (context, index) => _EntryRow(
                  // A drill can be in the list twice, so its id alone is no
                  // key.
                  key: ValueKey('$index:${ids[index]}'),
                  index: index,
                  drill: byId[ids[index]],
                  onRemove: () => notifier.removeDrillAt(playlistId, index),
                ),
                onMove: (from, to) => notifier.moveDrill(playlistId, from, to),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: PillButton(
                icon: Icons.play_arrow,
                label: context.tr('playlists.play'),
                onPressed: playlist.canPlay(drills)
                    ? () => playPlaylist(context, ref, playlist)
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The playlist's notes at the top of its page: the text under its
/// heading, with the button that opens it for writing, or one quiet button
/// that adds some while there are none. Long notes show their first lines
/// and open in place, so the drills stay on the first screen.
///
/// The text is shown, not a field: a tap on it brings up no keyboard, and
/// a link in it is only text.
class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.notes, required this.onEdit});

  final String notes;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, top: 4),
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text(context.tr('playlists.addNotes')),
            onPressed: onEdit,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Laid out as the Drills heading with its button further down.
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: SettingsSection(context.tr('playlists.notes'))),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.tr('common.edit')),
                onPressed: onEdit,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: CollapsibleText(
            text: notes,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}

/// One drill of the playlist: its place, name and summary, a button that
/// takes it out and the handle that moves it. Holding the row moves it as
/// well (issue #108); the handle does so without the wait, and shows that
/// the drills can be moved.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    super.key,
    required this.index,
    required this.drill,
    required this.onRemove,
  });

  final int index;

  /// Null only if the stored list names a drill that is gone.
  final CustomDrill? drill;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drill = this.drill;
    return HoldToMoveRow(
      index: index,
      handle: true,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 16),
        leading: SizedBox(
          width: 24,
          child: Text(
            '${index + 1}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        title: Text(
          drill?.name ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: drill == null
            ? null
            : Text(
                drill.config.hasLastBeep
                    ? drill.config.summary(context)
                    : context.tr('playlists.skipped'),
              ),
        trailing: IconButton(
          tooltip: context.tr('playlists.removeDrill'),
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: onRemove,
        ),
      ),
    );
  }
}

class _FullNote extends StatelessWidget {
  const _FullNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      context.tr('playlists.full', args: {'count': DrillPlaylist.maxDrills}),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

Future<void> _showAddDrills(BuildContext context, int playlistId) =>
    showModalBottomSheet<void>(
      context: context,
      // As tall as its drills need, up to the cap the sheet sets itself.
      isScrollControlled: true,
      builder: (_) => _AddDrillsSheet(playlistId: playlistId),
    );

/// The saved drills, each tap adding one to the end of the playlist. The
/// sheet stays open, so several drills, or the same one twice, go in one
/// visit. Above them is the row that makes a new drill and adds it (issue
/// #107), for a drill that is not saved yet.
class _AddDrillsSheet extends ConsumerStatefulWidget {
  const _AddDrillsSheet({required this.playlistId});

  final int playlistId;

  @override
  ConsumerState<_AddDrillsSheet> createState() => _AddDrillsSheetState();
}

class _AddDrillsSheetState extends ConsumerState<_AddDrillsSheet> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The New drill row. A drill made there is saved at the end of the
  /// drills, which is out of sight in a list of any length, so the list
  /// goes there: the row with its count is what says the drill was added.
  Future<void> _newDrill() async {
    final drill = await createDrillInPlaylist(context, ref, widget.playlistId);
    if (drill == null) return;
    // A list knows its full length only once its last rows are laid out.
    // Until then it goes by an estimate, and a move to the end can stop
    // short of it: look again after each one.
    for (var moves = 0; moves < 4; moves++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (_scroll.position.pixels >= end) return;
      // Not animated: the sheet is just coming back into view from under
      // the editor, and shows the place it is at.
      _scroll.jumpTo(end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlistId = widget.playlistId;
    final playlist = ref.watch(drillPlaylistProvider(playlistId));
    if (playlist == null) return const SizedBox.shrink();
    final drills = ref.watch(customDrillsProvider);
    final notifier = ref.read(drillPlaylistsProvider.notifier);
    final theme = Theme.of(context);
    final note = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final playable = drills.where((d) => d.config.hasLastBeep).length;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                context.tr('playlists.addDrill'),
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (playable == 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(context.tr('playlists.noEligible')),
              ),
            Flexible(
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                children: [
                  ListTile(
                    enabled: !playlist.isFull,
                    leading: const Icon(Icons.add),
                    title: Text(
                      context.tr('drills.new'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onTap: _newDrill,
                  ),
                  for (final d in drills)
                    _AddDrillTile(
                      drill: d,
                      timesIn:
                          playlist.drillIds.where((id) => id == d.id).length,
                      onAdd: d.config.hasLastBeep && !playlist.isFull
                          ? () => notifier.addDrill(playlistId, d.id)
                          : null,
                    ),
                ],
              ),
            ),
            if (playable > 0 && playable < drills.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child:
                    Text(context.tr('playlists.standardExcluded'), style: note),
              ),
            if (playlist.isFull)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _FullNote(),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.tr('common.done')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddDrillTile extends StatelessWidget {
  const _AddDrillTile({
    required this.drill,
    required this.timesIn,
    required this.onAdd,
  });

  final CustomDrill drill;

  /// How often the playlist has this drill already.
  final int timesIn;

  /// Null for a drill that can't be added.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      enabled: onAdd != null,
      title: Text(
        drill.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(drill.config.summary(context)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (timesIn > 0) ...[
            Text('$timesIn×', style: theme.textTheme.labelLarge),
            const SizedBox(width: 8),
          ],
          const Icon(Icons.add_circle_outline),
        ],
      ),
      onTap: onAdd,
    );
  }
}
