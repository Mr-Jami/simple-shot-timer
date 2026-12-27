// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// A clip's picture at [aspectRatio] (from the file, so the box has its
/// size before the first frame), else the decoder's once it knows, else
/// 16:9. Empty until the player is ready. [still] is a picture of the clip
/// that covers the video, or stands in for it when there is no [player].
/// [foreground] covers the picture exactly (the overlay preview).
class ClipVideo extends StatelessWidget {
  const ClipVideo({
    super.key,
    required this.player,
    this.aspectRatio,
    this.still,
    this.foreground,
  });

  final VideoPlayerController? player;
  final double? aspectRatio;
  final ui.Image? still;
  final Widget? foreground;

  @override
  Widget build(BuildContext context) {
    final player = this.player;
    if (player == null) return _picture(null, null);
    return ValueListenableBuilder(
      valueListenable: player,
      builder: (context, value, _) => _picture(
        value.isInitialized ? value.aspectRatio : null,
        // A fresh widget per controller: reusing the platform view for
        // another controller freezes the picture.
        value.isInitialized
            ? VideoPlayer(player, key: ObjectKey(player))
            : null,
      ),
    );
  }

  Widget _picture(double? decoded, Widget? video) => AspectRatio(
        aspectRatio: aspectRatio ?? decoded ?? 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (video != null) video,
            if (still != null) RawImage(image: still, fit: BoxFit.fill),
            if (foreground != null) foreground!,
          ],
        ),
      );
}
