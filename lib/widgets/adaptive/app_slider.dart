// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/apple_look.dart';

/// A slider. On iPhone it is moved by its thumb only: a drag that begins far
/// from it, a tap, or a scroll that begins on the slider, changes nothing.
/// The finger need not hit the thumb, near it is enough (issue #160).
///
/// The look is the theme's. It is not `CupertinoSlider`, because the unfilled
/// part of that one can hardly be told from a page (issue #129).
class AppSlider extends StatefulWidget {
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
  State<AppSlider> createState() => _AppSliderState();
}

class _AppSliderState extends State<AppSlider> {
  /// Where the thumb was when the finger came down.
  double? _from;

  /// Whether it has left that place since.
  var _moved = false;

  void _start(double value) {
    _from = value;
    _moved = false;
  }

  /// The slider can report its value for a touch that has moved nothing too,
  /// a tap or the beginning of a scroll. Passed on, it would still change what
  /// is set: a delay of 1.4 s comes back a hair off, which counts as a change,
  /// and is then pulled to the half second next to it.
  void _change(double value) {
    if (!_moved && value == _from) return;
    _moved = true;
    widget.onChanged(value);
  }

  void _end(double value) {
    if (_moved) widget.onChangeEnd?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final apple = context.appleLook;
    final slider = Slider(
      value: widget.value,
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      onChangeStart: apple ? _start : null,
      onChanged: apple ? _change : widget.onChanged,
      onChangeEnd: apple ? _end : widget.onChangeEnd,
      // Not slideThumb: that one looks where the finger is once it has moved
      // 18 px, when a quick one has long left the thumb. The slider then
      // ignores the whole drag.
      allowedInteraction: apple ? SliderInteraction.slideOnly : null,
    );
    if (!apple) return slider;
    final share = widget.max > widget.min
        ? (widget.value - widget.min) / (widget.max - widget.min)
        : 0.0;
    return _ThumbOnly(
      thumb:
          Directionality.of(context) == TextDirection.ltr ? share : 1 - share,
      theme: SliderTheme.of(context),
      child: slider,
    );
  }
}

/// Lets a finger through to the slider only where it touches down on the
/// thumb or near it, as `CupertinoSlider` does it.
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

  /// The thumb and 30 to each side of it. `CupertinoSlider` has 8, which
  /// takes aiming.
  static const _reach = CupertinoThumbPainter.radius + 30;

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
