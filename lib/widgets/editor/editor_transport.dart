// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

import '../../i18n/app_localizations.dart';
import '../../services/video/marker_doc.dart';
import '../../utils/time_format.dart';
import '../timeline/timeline_controller.dart';

/// The video editor's time readout (from START, or in the video before
/// START is set) and its transport: previous marker, play, next marker.
///
/// While the playhead rests on a marker, however it got there, the readout
/// is a live region that names it, so a screen reader reads it out: the
/// timeline itself is a picture and says nothing. A live region because
/// Android no longer wants announcements (see SemanticsService).
class EditorTransport extends StatelessWidget {
  const EditorTransport({
    super.key,
    required this.player,
    required this.timeline,
    required this.startMs,
    required this.shots,
    this.reopening = false,
    required this.onPlay,
    required this.onPrevious,
    required this.onNext,
  });

  final VideoPlayerController player;
  final TimelineController timeline;
  final int? startMs;

  /// The string's shots, to number the one the playhead is on.
  final List<EditShot> shots;

  /// The player is about to be open again: Play stays on, not grey for the
  /// blink of an eye.
  final bool reopening;
  final VoidCallback onPlay;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  /// The marker the playhead rests on, as a screen reader says it: "START" or
  /// "Shot 2 of 4, 2.491 seconds". Null while the timeline moves, not on a
  /// marker, and before START is set.
  String? _landedOn(BuildContext context) {
    final start = startMs;
    if (start == null || timeline.motion != TimelineMotion.idle) return null;
    final ms = timeline.playheadMs.round();
    if (ms == start) return context.tr('editor.start');
    final index = shots.indexWhere((s) => s.ms == ms);
    if (index < 0) return null;
    return context.tr('editor.shotOf', args: {
      'number': index + 1,
      'count': shots.length,
      // Only spoken, so with the language's own decimal sign: "2.491" is
      // over two thousand in German.
      'seconds':
          NumberFormat('0.000', context.dateLocale).format((ms - start) / 1000),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = startMs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            // Changes with the playhead without repainting the page.
            child: RepaintBoundary(
              child: ListenableBuilder(
                listenable: timeline,
                builder: (context, _) {
                  final ms = (timeline.playheadMs - (start ?? 0)).round();
                  final landedOn = _landedOn(context);
                  return MergeSemantics(
                    child: Semantics(
                      liveRegion: landedOn != null,
                      label: landedOn,
                      excludeSemantics: landedOn != null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${ms < 0 ? '−' : ''}'
                            '${formatSeconds(ms.abs(), decimals: 3)}s',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            context.tr(start == null
                                ? 'editor.inVideo'
                                : 'editor.fromStart'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('editor.previous'),
            icon: const Icon(Icons.skip_previous_outlined),
            onPressed: onPrevious,
          ),
          ValueListenableBuilder(
            valueListenable: player,
            builder: (context, value, _) => IconButton.filled(
              tooltip:
                  context.tr(value.isPlaying ? 'editor.pause' : 'editor.play'),
              icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: value.isInitialized || reopening ? onPlay : null,
            ),
          ),
          IconButton(
            tooltip: context.tr('editor.next'),
            icon: const Icon(Icons.skip_next_outlined),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}
