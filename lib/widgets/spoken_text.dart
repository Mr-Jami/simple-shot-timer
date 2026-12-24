// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../utils/motion.dart';

/// A text that a screen reader reads out when it appears, and that fades
/// in. With a new [round] it does both once more: when a second try fails
/// like the first, nothing else shows that the tap did anything.
class SpokenText extends StatelessWidget {
  const SpokenText(
    this.text, {
    super.key,
    this.round = 0,
    this.textAlign,
    this.style,
  });

  final String text;
  final int round;
  final TextAlign? textAlign;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey(round),
        tween: Tween(begin: 0, end: 1),
        duration: motion(context, kMotionMedium),
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: Semantics(
          liveRegion: true,
          child: Text(text, textAlign: textAlign, style: style),
        ),
      );
}
