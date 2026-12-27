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
    // The same widgets with a player and without: [foreground] keeps its
    // state when one goes or comes.
    return ListenableBuilder(
      listenable: player ?? Listenable.merge(const []),
      builder: (context, _) {
        final ready = player != null && player.value.isInitialized;
        return AspectRatio(
          aspectRatio:
              aspectRatio ?? (ready ? player.value.aspectRatio : 16 / 9),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // A fresh widget per controller: reusing the platform view for
              // another controller freezes the picture.
              if (ready) VideoPlayer(player, key: ObjectKey(player)),
              if (still != null) RawImage(image: still, fit: BoxFit.fill),
              if (foreground != null) foreground!,
            ],
          ),
        );
      },
    );
  }
}
