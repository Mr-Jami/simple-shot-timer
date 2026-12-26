// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';

/// Tops the Timer tab while a string runs (issue #127): the drill with its
/// par or stage time, a line that fills until the beep at that time, and the
/// cycle when there are several. Nothing here can be tapped: nothing opens
/// during a run.
class RunHeader extends StatelessWidget {
  const RunHeader({
    super.key,
    required this.config,
    required this.elapsedMs,
    required this.cycle,
    this.drillName,
    this.compact = false,
  });

  final DrillConfig config;

  /// The running time on screen, of the par cycle [cycle].
  final int elapsedMs;
  final int cycle;

  /// The saved drill that runs, unless the screen names it elsewhere.
  final String? drillName;

  /// Leaves the drill and its time out, for a short screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final beepMs = config.beepMs;
    return Padding(
      padding: EdgeInsets.only(top: compact ? 0 : 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (!compact)
            _Strip(name: drillName, time: config.timeLabel(context)),
          if (beepMs != null) _BeepLine(progress: elapsedMs / beepMs),
          if (config.drillMode == DrillMode.par && config.parRepeatCount > 1)
            Text(
              context.tr('home.cycleOf', args: {
                'current': cycle,
                'total': config.parRepeatCount,
              }),
              style: theme.textTheme.titleMedium?.copyWith(
                letterSpacing: 2,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// "El Presidente · Par 2.0s" on one line. A long name is cut, never the time.
class _Strip extends StatelessWidget {
  const _Strip({required this.name, required this.time});
  final String? name;
  final String? time;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    final (name, time) = (this.name, this.time);
    return MergeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (name != null)
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // As wide as what is left of the name.
                textWidthBasis: TextWidthBasis.longestLine,
                style: style,
              ),
            ),
          if (name != null && time != null) Text(' · ', style: style),
          if (time != null) Text(time, style: style),
        ],
      ),
    );
  }
}

/// Fills until the beep, which sounds at the mark on its right end, and stays
/// full after it: also during the rest, so that it does not give away when
/// the next start beep comes.
///
/// Not for a screen reader: the par time is written above, and the beep says
/// the rest.
class _BeepLine extends StatelessWidget {
  const _BeepLine({required this.progress});

  /// 1 at the beep, and beyond it above that.
  final double progress;

  static const double _thickness = 6;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget bar(Color color) => Container(
          height: _thickness,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(_thickness / 2),
          ),
        );
    return ExcludeSemantics(
      child: Padding(
        // As wide as the microphone's line.
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          spacing: 2,
          children: [
            Expanded(
              child: Stack(
                children: [
                  bar(kMiddleGrey),
                  FractionallySizedBox(
                    widthFactor: math.min(1, progress),
                    child: bar(scheme.onSurface),
                  ),
                ],
              ),
            ),
            Container(width: 3, height: 16, color: scheme.onSurface),
          ],
        ),
      ),
    );
  }
}
