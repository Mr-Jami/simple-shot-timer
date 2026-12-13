// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/playlist_session.dart';

/// Tops the Timer tab while a playlist plays (issue #89): its name, the
/// place in it in words ("Drill 2 of 5 · Bill Drill"), and one mark per
/// drill. Drills that are done are filled in, the one the user is at is
/// outlined, the ones to come are grey.
class PlaylistBar extends StatelessWidget {
  const PlaylistBar({super.key, required this.session, required this.onEnd});

  final PlaylistSession session;

  /// Leaves the playlist; null while a string runs, where the button is
  /// greyed out like the tabs.
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = session.doneCount;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.playlist_play, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        context.tr('playlists.position', args: {
                          'current': session.index + 1,
                          'total': session.steps.length,
                          'name': session.current.name,
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('playlists.end'),
                  icon: const Icon(Icons.close),
                  onPressed: onEnd,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              // The words above say the same.
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < session.steps.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: _Mark(
                          state: i < done
                              ? _MarkState.done
                              : i == done
                                  ? _MarkState.current
                                  : _MarkState.ahead,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _MarkState { done, current, ahead }

class _Mark extends StatelessWidget {
  const _Mark({required this.state});
  final _MarkState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ahead = scheme.onSurface.withValues(alpha: 0.24);
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: switch (state) {
          _MarkState.done => scheme.primary,
          _MarkState.current => Colors.transparent,
          _MarkState.ahead => ahead,
        },
        border: switch (state) {
          _MarkState.current => Border.all(width: 1.5, color: scheme.primary),
          _MarkState.done || _MarkState.ahead => null,
        },
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}
