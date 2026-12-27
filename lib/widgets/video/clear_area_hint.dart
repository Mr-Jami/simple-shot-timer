// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/video/hud.dart';
import '../../utils/motion.dart';

/// The outlines of the area and of the buttons.
const _ink = Color(0xE6FFFFFF);

/// What Reels, Shorts and TikTok cover of a tall clip, shaded over its
/// preview with a few of their buttons: what "Keep clear of Reels and TikTok
/// buttons" keeps the overlay out of ([HudLayout.clearOfButtons]).
///
/// It shows for [shownFor] when it comes up with the choice on, when the
/// choice is turned on and when the overlay moves to another corner. Then it
/// fades, as it is not part of the video. Laid out in the clip's own pixels
/// ([frame]) and scaled to the box it fills, like the overlay.
class ClearAreaHint extends StatefulWidget {
  const ClearAreaHint({super.key, required this.frame, required this.options});

  static const shownFor = Duration(seconds: 3);

  final Size frame;
  final HudOptions options;

  @override
  State<ClearAreaHint> createState() => _ClearAreaHintState();
}

class _ClearAreaHintState extends State<ClearAreaHint> {
  /// Runs while the area shows.
  Timer? _shown;
  bool get _visible => _shown?.isActive ?? false;

  @override
  void initState() {
    super.initState();
    if (widget.options.clearOfButtons) _show();
  }

  @override
  void didUpdateWidget(ClearAreaHint old) {
    super.didUpdateWidget(old);
    final before = old.options;
    final now = widget.options;
    if (!now.clearOfButtons) {
      _shown?.cancel();
    } else if (!before.clearOfButtons || before.corner != now.corner) {
      _show();
    }
  }

  void _show() {
    _shown?.cancel();
    _shown = Timer(ClearAreaHint.shownFor, () => setState(() {}));
  }

  @override
  void dispose() {
    _shown?.cancel();
    super.dispose();
  }

  // The apps' like, comment, share and more buttons, from the top.
  static const _buttons = [
    Icons.favorite_border,
    Icons.mode_comment_outlined,
    Icons.send_outlined,
    Icons.more_horiz,
  ];

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    final free = HudLayout.clearOfButtons(frame);
    final unit = frame.shortestSide / 20;

    // A line of the caption.
    Widget line(double width) => Container(
          width: width * unit,
          height: 0.45 * unit,
          margin: EdgeInsets.only(top: 0.6 * unit),
          decoration: BoxDecoration(
            color: _ink,
            borderRadius: BorderRadius.circular(unit),
          ),
        );

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: motion(context, kMotionMedium),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(
            size: frame,
            child: CustomPaint(
              painter: _CoveredPainter(free),
              child: Stack(
                children: [
                  Positioned(
                    left: free.right,
                    right: 0,
                    bottom: frame.height - free.bottom,
                    child: Column(
                      children: [
                        for (final icon in _buttons)
                          Padding(
                            padding: EdgeInsets.only(bottom: 1.1 * unit),
                            child: Icon(icon, size: 1.6 * unit, color: _ink),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: free.left,
                    top: free.bottom + 0.4 * unit,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [line(5), line(11), line(8)],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Greys out all but [free] and the margin beside it, with a line around it.
/// One shape, so no seams show; a grey that is seen on dark and on bright
/// footage.
class _CoveredPainter extends CustomPainter {
  const _CoveredPainter(this.free);

  final Rect free;

  @override
  void paint(Canvas canvas, Size size) {
    final open = Rect.fromLTRB(0, free.top, free.right, free.bottom);
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRect(open),
        Paint()..color = const Color(0x99707070),
      )
      ..drawPath(
        Path()
          ..moveTo(0, open.top)
          ..lineTo(open.right, open.top)
          ..lineTo(open.right, open.bottom)
          ..lineTo(0, open.bottom),
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide / 200,
      );
  }

  @override
  bool shouldRepaint(_CoveredPainter old) => old.free != free;
}
