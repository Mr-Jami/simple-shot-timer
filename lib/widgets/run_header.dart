// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';

/// Tops the Timer tab while a string runs (issue #127): the drill with its
/// par or stage time, and the cycle when there are several. Nothing here can
/// be tapped: nothing opens during a run.
class RunHeader extends StatelessWidget {
  const RunHeader({
    super.key,
    required this.config,
    required this.cycle,
    this.drillName,
    this.compact = false,
  });

  final DrillConfig config;

  /// The par cycle on screen.
  final int cycle;

  /// The saved drill that runs, unless the screen names it elsewhere.
  final String? drillName;

  /// Leaves the drill and its time out, for a short screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: compact ? 0 : 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (!compact)
            _Strip(name: drillName, time: config.timeLabel(context)),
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
