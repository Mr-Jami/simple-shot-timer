// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import 'spoken_text.dart';

/// What stands in place of a list or a page with nothing to show: an icon,
/// a line that says why, and the button to change that. On the Drills tab
/// that is a list with no entry yet; see also `LoadFailed`.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    required this.actionIcon,
    required this.actionLabel,
    required this.onAction,
    this.spokenRound,
  });

  final IconData icon;
  final String message;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback onAction;

  /// Set when [message] comes unasked, as in `LoadFailed`: it is read out
  /// then, and once more with each new number (see [SpokenText.round]).
  final int? spokenRound;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    final round = spokenRound;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            if (round == null)
              Text(message, textAlign: TextAlign.center, style: style)
            else
              SpokenText(
                message,
                round: round,
                textAlign: TextAlign.center,
                style: style,
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: Icon(actionIcon),
              label: Text(actionLabel),
              onPressed: onAction,
            ),
          ],
        ),
      ),
    );
  }
}
