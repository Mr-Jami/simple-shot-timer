// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_config.dart';

/// A drill's setup on the Timer tab, one chip each for its mode, its start
/// delay and its par or stage time, led by the name of the drill when there
/// is one to show: the saved drill the current settings match.
///
/// With [onSetup] and [onDrill] the chips are buttons (issue #115). They
/// look the same as the ones that only tell, with no arrow. What makes them
/// buttons is a pressed state, room for a finger around them, and for a
/// screen reader the role and a hint.
class SetupChips extends StatelessWidget {
  const SetupChips({
    super.key,
    required this.config,
    this.drillName,
    this.onSetup,
    this.onDrill,
  });

  final DrillConfig config;
  final String? drillName;

  /// A tap on any chip but the name; null where nothing can be set up.
  final VoidCallback? onSetup;

  /// A tap on the drill's name; null where it leads nowhere.
  final VoidCallback? onDrill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelMedium;
    final name = drillName;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      // Buttons bring the room between two rows along.
      runSpacing: onSetup == null ? 8 : 0,
      children: [
        // Emphasised, so that it is seen at a glance which saved drill the
        // chips next to it describe (issue #24).
        if (name != null)
          _Chip(
            outline: scheme.primary,
            hint: context.tr('setup.drillHint'),
            onTap: onDrill,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bookmark, size: 14, color: scheme.primary),
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final label in config.chipLabels(context))
          _Chip(
            hint: context.tr('setup.openHint'),
            onTap: onSetup,
            child: Text(
              label,
              style: style?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// One pill, the same with and without [onTap]. As a button it is at least
/// 48 dp high to a finger, with the pill in the middle.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.child,
    required this.hint,
    required this.onTap,
    this.outline,
  });

  final Widget child;

  /// What a screen reader says a tap does.
  final String hint;
  final VoidCallback? onTap;
  final Color? outline;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    final outline = this.outline;
    final shape = StadiumBorder(
      side: outline == null ? BorderSide.none : BorderSide(color: outline),
    );
    // The outline is drawn inside the pill.
    final padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4)
        .add(shape.dimensions);
    if (onTap == null) {
      return DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: shape),
        child: Padding(padding: padding, child: child),
      );
    }
    // The button is a node of its own to a screen reader, and the hint
    // would be another one next to it.
    return MergeSemantics(
      child: Semantics(
        hint: hint,
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor: color,
            shape: shape,
            side: shape.side,
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
          ),
          onPressed: onTap,
          child: child,
        ),
      ),
    );
  }
}
