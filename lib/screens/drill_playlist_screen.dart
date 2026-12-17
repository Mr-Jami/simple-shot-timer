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
import '../widgets/pill_button.dart';
import '../widgets/settings_slider.dart';
import '../widgets/settings_widgets.dart';
import 'drill_playlist_flows.dart';
import 'drill_share_flows.dart';

enum _PlaylistAction { rename, share, delete }

const _breakUnit = ScaledIntUnit(suffix: 's');

/// One playlist (issue #89): how it moves from drill to drill, its drills in
/// order, and PLAY. Every change is saved as it is made, like a setting.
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
              child: ReorderableListView.builder(
                // Dragged by its handle only, so the row can scroll the
                // list and its remove button stays a plain tap.
                buildDefaultDragHandles: false,
                header: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                // Flutter counts the target with the dragged row still in
                // the list.
                onReorder: (from, to) => notifier.moveDrill(
                  playlistId,
                  from,
                  to > from ? to - 1 : to,
                ),
                // Room to drag a drill below the last one.
                footer: const SizedBox(height: 16),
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

/// One drill of the playlist: its place, name and summary, a button that
/// takes it out and the handle that moves it.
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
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
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: context.tr('playlists.removeDrill'),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: onRemove,
              ),
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.drag_handle),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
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
/// visit.
class _AddDrillsSheet extends ConsumerWidget {
  const _AddDrillsSheet({required this.playlistId});

  final int playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                shrinkWrap: true,
                children: [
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
