// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme/apple_look.dart';

/// One of a few, side by side: a segmented button on Android, a sliding
/// control on iPhone. The selected one is ink with paper text on both
/// (issue #121).
class AppSegments<T extends Object> extends StatelessWidget {
  const AppSegments({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.narrow = false,
  });

  /// Each with a label or an icon; an icon needs a tooltip, which is also
  /// its name for a screen reader.
  final List<ButtonSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Less room beside the labels, where they are long.
  final bool narrow;

  /// The height of a segment on iPhone.
  static const double _height = 36;

  @override
  Widget build(BuildContext context) {
    if (!context.appleLook) {
      return SegmentedButton<T>(
        showSelectedIcon: false,
        style: narrow
            ? SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              )
            : null,
        segments: segments,
        selected: {selected},
        onSelectionChanged: (s) => onChanged(s.single),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<T>(
        groupValue: selected,
        thumbColor: Theme.of(context).colorScheme.onSurface,
        onValueChanged: (value) {
          if (value != null && value != selected) onChanged(value);
        },
        children: {
          for (final segment in segments)
            segment.value: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _height),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: narrow ? 4 : 8),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: _OnThumb(
                    child: Semantics(
                      label: segment.tooltip,
                      child: segment.label ?? segment.icon,
                    ),
                  ),
                ),
              ),
            ),
        },
      ),
    );
  }
}

/// Draws [child] in paper where the thumb is and in ink elsewhere.
///
/// Where the thumb is, only the control knows: while a finger drags it, it
/// is over a segment that is not selected yet. The control tells by the
/// weight it gives the label there, w600 in place of w500, and fades from
/// one to the other.
class _OnThumb extends StatelessWidget {
  const _OnThumb({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final off = FontWeight.w500.value;
    final weight = DefaultTextStyle.of(context).style.fontWeight?.value ?? off;
    final on = FontWeight.w600.value;
    final color = Color.lerp(
      scheme.onSurface,
      scheme.surface,
      ((weight - off) / (on - off)).clamp(0, 1).toDouble(),
    );
    return IconTheme.merge(
      data: IconThemeData(color: color, size: 18),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: color),
        child: child,
      ),
    );
  }
}
