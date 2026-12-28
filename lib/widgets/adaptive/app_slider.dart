// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/apple_look.dart';

/// A slider. On iPhone it is moved by its thumb only: a tap beside it, or a
/// scroll that begins on the slider, changes nothing.
///
/// The look is the theme's. It is not `CupertinoSlider`, because the unfilled
/// part of that one can hardly be told from a page (issue #129).
class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.onChanged,
    this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final apple = context.appleLook;
    final slider = Slider(
      value: value,
      min: min,
      max: max,
      divisions: divisions,
      onChanged: onChanged,
      onChangeEnd: onChangeEnd,
      // Not slideThumb: that one looks where the finger is once it has moved
      // 18 px, when a quick one has long left the thumb. The slider then
      // ignores the whole drag.
      allowedInteraction: apple ? SliderInteraction.slideOnly : null,
    );
    if (!apple) return slider;
    final share = max > min ? (value - min) / (max - min) : 0.0;
    return _ThumbOnly(
      thumb:
          Directionality.of(context) == TextDirection.ltr ? share : 1 - share,
      theme: SliderTheme.of(context),
      child: slider,
    );
  }
}

/// Lets a finger through to the slider only where it touches down on the
/// thumb, as `CupertinoSlider` does it.
class _ThumbOnly extends SingleChildRenderObjectWidget {
  const _ThumbOnly({
    required this.thumb,
    required this.theme,
    required super.child,
  });

  /// Where the thumb is on the track: 0 is its left end, 1 its right one.
  final double thumb;
  final SliderThemeData theme;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderThumbOnly(thumb, theme);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderThumbOnly renderObject,
  ) =>
      renderObject
        ..thumb = thumb
        ..theme = theme;
}

class _RenderThumbOnly extends RenderProxyBox {
  _RenderThumbOnly(this.thumb, this.theme);

  // Only read when a finger comes down, so a change needs no new layout.
  double thumb;
  SliderThemeData theme;

  /// The thumb and 8 around it, as `CupertinoSlider` has it.
  static const _reach = CupertinoThumbPainter.radius + 8;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final track = theme.trackShape!.getPreferredRect(
      parentBox: this,
      sliderTheme: theme,
    );
    final middle = track.left + thumb * track.width;
    return (position.dx - middle).abs() <= _reach &&
        super.hitTest(result, position: position);
  }
}
