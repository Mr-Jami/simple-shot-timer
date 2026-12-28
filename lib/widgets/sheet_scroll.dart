// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// The part of a bottom sheet that scrolls (issue #160). With [child] at its
/// top, a drag down on it moves the sheet, as one on the sheet's title does.
/// Every other drag scrolls it.
///
/// Left alone, a list keeps every drag up or down to itself, even when all
/// of it is in view, and the sheet can only be closed by its title.
///
/// A drag that scrolls back to the top ends there. It takes the next one to
/// close the sheet, so a quick scroll never throws away what it shows.
class SheetScroll extends StatefulWidget {
  const SheetScroll({super.key, required this.child});

  /// A list, or another widget that scrolls up and down.
  final Widget child;

  @override
  State<SheetScroll> createState() => _SheetScrollState();
}

class _SheetScrollState extends State<SheetScroll> {
  /// How much of [SheetScroll.child] is scrolled out of view at its top. Only
  /// read when a finger moves, so a change needs no rebuild.
  double _above = 0;

  bool _follow(ScrollMetrics metrics, int depth) {
    if (depth == 0) _above = metrics.extentBefore;
    return false;
  }

  /// What the sheet has set up for a drag on itself: how far it follows the
  /// finger, and what closes it.
  GestureRecognizerFactory? _sheetDrag() {
    GestureRecognizerFactory? drag;
    context.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is RawGestureDetector) {
        drag = widget.gestures[VerticalDragGestureRecognizer];
      }
      return drag == null;
    });
    return drag;
  }

  @override
  Widget build(BuildContext context) {
    final sheetDrag = _sheetDrag();
    final gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _follow(n.metrics, n.depth),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) => _follow(n.metrics, n.depth),
            child: widget.child,
          ),
        ),
        // On top of the list and not around it: of two drags that reach
        // their threshold with the same move, the one on top wins.
        if (sheetDrag != null)
          Positioned.fill(
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              gestures: {
                _PullDown: GestureRecognizerFactoryWithHandlers<_PullDown>(
                  () => _PullDown(atTop: () => _above <= 0, debugOwner: this),
                  (drag) {
                    sheetDrag.initializer(drag);
                    // The threshold of the list, which is not that of the
                    // sheet: many Android phones have one of their own.
                    drag.gestureSettings = gestureSettings;
                  },
                ),
              },
            ),
          ),
      ],
    );
  }
}

/// A drag down that begins while [atTop].
class _PullDown extends VerticalDragGestureRecognizer {
  _PullDown({required this.atTop, super.debugOwner});

  final bool Function() atTop;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved > 0 &&
      atTop() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}
