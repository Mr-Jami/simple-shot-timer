// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The title of a page. A translation that is too long for the line shrinks
/// until it fits instead of losing its end (issue #132). Where that would
/// leave it too small to read, with large text next to a wide Save button,
/// it breaks into two lines first.
///
/// For the app's own titles. A name someone typed can be long enough to
/// shrink to nothing readable, and is cut off instead.
class FittedTitle extends StatelessWidget {
  const FittedTitle(
    this.text, {
    super.key,
    this.style,
    this.maxHeight,
  });

  /// The size of the letters below which one line becomes two.
  static const double smallestLine = 15;

  final String text;

  /// The app bar's own style when null.
  final TextStyle? style;

  /// The height of an app bar when null, which does not keep its title from
  /// growing past its edges. A heading that is as high as its title has no
  /// limit.
  final double? maxHeight;

  /// Between two lines and the edges of the low bar of an iPhone.
  static const double _barInset = 2;

  @override
  Widget build(BuildContext context) {
    final lowBar = AppBarTheme.of(context).toolbarHeight;
    final fontSize = MediaQuery.textScalerOf(context)
        .scale(DefaultTextStyle.of(context).style.merge(style).fontSize!);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: maxHeight ??
            (lowBar == null ? kToolbarHeight : lowBar - 2 * _barInset),
      ),
      child: LayoutBuilder(
        builder: (context, room) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            // As wide as a line can be and still have [smallestLine] once
            // it is shrunk into the room.
            constraints: BoxConstraints(
              maxWidth: room.maxWidth * math.max(1, fontSize / smallestLine),
            ),
            child: Text(
              text,
              maxLines: 2,
              softWrap: true,
              textWidthBasis: TextWidthBasis.longestLine,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
