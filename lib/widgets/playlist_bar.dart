// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/playlist_session.dart';

/// Tops the Timer tab while a playlist plays (issue #89): its name, the
/// place in it in words ("Drill 2 of 5 · Bill Drill"), and one mark per
/// drill. Drills that have been run are filled in, the one the user is at is
/// outlined, all others are grey. A tap on a mark goes to its drill (issue
/// #160), and a long press says which one that is.
class PlaylistBar extends StatelessWidget {
  const PlaylistBar({
    super.key,
    required this.session,
    required this.onGoTo,
    required this.onEnd,
  });

  final PlaylistSession session;

  /// Goes to the drill at a place in the playlist; null while a string runs.
  final ValueChanged<int>? onGoTo;

  /// Leaves the playlist; null while a string runs, where the button is
  /// greyed out like the tabs.
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onGoTo = this.onGoTo;
    String position(int i) => context.tr('playlists.position', args: {
          'current': i + 1,
          'total': session.steps.length,
          'name': session.steps[i].name,
        });
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Stack(
              children: [
                Container(
                  constraints: const BoxConstraints(minHeight: 74),
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 0, 22),
                  child: Row(
                    children: [
                      Icon(Icons.playlist_play, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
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
                              position(session.index),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Over the foot of the words, which take no touch: below
                // them there is no room for a finger, and a higher bar would
                // take it from the time.
                PositionedDirectional(
                  start: 10,
                  end: 0,
                  bottom: 0,
                  height: _Mark.touchHeight,
                  child: Row(
                    children: [
                      for (var i = 0; i < session.steps.length; i++)
                        Expanded(
                          child: _Mark(
                            label: position(i),
                            state: i == session.place
                                ? _MarkState.current
                                : session.ran.contains(i)
                                    ? _MarkState.done
                                    : _MarkState.open,
                            onTap: onGoTo == null ? null : () => onGoTo(i),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Beside the marks and not above them: a finger that misses the
          // last one must not end the playlist.
          IconButton(
            tooltip: context.tr('playlists.end'),
            icon: const Icon(Icons.close),
            onPressed: onEnd,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

enum _MarkState { done, current, open }

/// One drill of the playlist: a thin mark that takes a touch above and below
/// it too, and up to the mark beside it.
class _Mark extends StatelessWidget {
  const _Mark({required this.label, required this.state, required this.onTap});

  /// The drill, for a long press and for a screen reader.
  final String label;
  final _MarkState state;
  final VoidCallback? onTap;

  static const double touchHeight = 36;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final open = scheme.onSurface.withValues(alpha: 0.24);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: state == _MarkState.current,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 6,
              margin: const EdgeInsets.fromLTRB(2, 0, 2, 12),
              decoration: BoxDecoration(
                color: switch (state) {
                  _MarkState.done => scheme.primary,
                  _MarkState.current => Colors.transparent,
                  _MarkState.open => open,
                },
                border: switch (state) {
                  _MarkState.current =>
                    Border.all(width: 1.5, color: scheme.primary),
                  _MarkState.done || _MarkState.open => null,
                },
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
