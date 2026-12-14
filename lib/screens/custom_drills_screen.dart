// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../providers/custom_drills_provider.dart';
import '../widgets/drill_tile.dart';
import '../widgets/empty_state.dart';
import '../widgets/tab_header.dart';
import 'custom_drill_flows.dart';
import 'drill_playlist_flows.dart';
import 'drill_playlists_view.dart';

enum _DrillAction { apply, rename, overwrite, delete }

enum _Section { drills, playlists }

/// The Drills tab: the saved drills (issue #24) and, one switch away, the
/// playlists that run them one after another (issue #89). The heading and
/// its button follow the switch: they name and add to whichever of the two
/// is showing.
class CustomDrillsScreen extends ConsumerStatefulWidget {
  const CustomDrillsScreen({super.key});

  @override
  ConsumerState<CustomDrillsScreen> createState() => _CustomDrillsScreenState();
}

class _CustomDrillsScreenState extends ConsumerState<CustomDrillsScreen> {
  _Section _section = _Section.drills;

  @override
  Widget build(BuildContext context) {
    final onDrills = _section == _Section.drills;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          TabHeader(
            title: context.tr(
              onDrills ? 'drills.manageTitle' : 'playlists.title',
            ),
            actions: [
              if (onDrills)
                IconButton(
                  tooltip: context.tr('drills.saveCurrent'),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  onPressed: () => saveCurrentDrill(context, ref),
                )
              else
                IconButton(
                  tooltip: context.tr('playlists.new'),
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => createPlaylist(context, ref),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Section>(
                showSelectedIcon: false,
                // The selected side inverts (ink pill, paper label), like a
                // selected chip and the tab bar: it says where the user is.
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: scheme.onSurface,
                  selectedForegroundColor: scheme.surface,
                ),
                segments: [
                  for (final (section, key) in [
                    (_Section.drills, 'nav.drills'),
                    (_Section.playlists, 'playlists.title'),
                  ])
                    ButtonSegment(
                      value: section,
                      label: Text(
                        context.tr(key),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {_section},
                onSelectionChanged: (s) => setState(() => _section = s.single),
              ),
            ),
          ),
          Expanded(
            child: onDrills ? const _DrillsList() : const DrillPlaylistsView(),
          ),
        ],
      ),
    );
  }
}

/// Tap a saved drill to apply it; rename, overwrite with the current
/// settings or delete it from its menu.
class _DrillsList extends ConsumerWidget {
  const _DrillsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drills = ref.watch(customDrillsProvider);
    final activeId = ref.watch(activeDrillProvider.select((d) => d?.id));
    if (drills.isEmpty) {
      return EmptyState(
        icon: Icons.bookmarks_outlined,
        message: context.tr('drills.empty'),
        actionIcon: Icons.bookmark_add_outlined,
        actionLabel: context.tr('drills.saveCurrent'),
        onAction: () => saveCurrentDrill(context, ref),
      );
    }
    return ListView.separated(
      itemCount: drills.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final d = drills[index];
        return DrillTile(
          drill: d,
          active: d.id == activeId,
          onTap: () => applyDrill(context, ref, d),
          trailing: PopupMenuButton<_DrillAction>(
            onSelected: (action) => _run(context, ref, d, action),
            itemBuilder: (_) => _menuItems(context),
          ),
        );
      },
    );
  }
}

Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  CustomDrill drill,
  _DrillAction action,
) =>
    switch (action) {
      _DrillAction.apply => applyDrill(context, ref, drill),
      _DrillAction.rename => renameDrill(context, ref, drill),
      _DrillAction.overwrite => overwriteDrill(context, ref, drill),
      _DrillAction.delete => deleteDrill(context, ref, drill),
    };

List<PopupMenuEntry<_DrillAction>> _menuItems(BuildContext context) => [
      PopupMenuItem(
        value: _DrillAction.apply,
        child: Text(context.tr('common.apply')),
      ),
      PopupMenuItem(
        value: _DrillAction.rename,
        child: Text(context.tr('common.rename')),
      ),
      PopupMenuItem(
        value: _DrillAction.overwrite,
        child: Text(context.tr('drills.overwriteCurrent')),
      ),
      PopupMenuItem(
        value: _DrillAction.delete,
        child: Text(
          context.tr('common.delete'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    ];
