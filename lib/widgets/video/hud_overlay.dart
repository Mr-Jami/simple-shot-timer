// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../i18n/app_localizations.dart';
import '../../services/video/hud.dart';
import '../../services/video/hud_painter.dart';

/// The overlay's words in the app's language.
extension HudLabelsOf on BuildContext {
  HudLabels get hudLabels => HudLabels(
        total: tr('review.summary.total'),
        first: tr('review.summary.first'),
        average: tr('review.summary.average'),
        fastest: tr('review.summary.fastest'),
        shots: tr('review.summary.shots'),
        penaltyTemplate:
            tr('review.penalty', args: {'seconds': HudLabels.placeholder}),
        locale: dateLocale,
      );
}

/// The overlay over a clip, laid out in the clip's own pixels ([frame])
/// and scaled to the box it fills, so the preview matches the export.
/// [timeMs] is read on every paint, which [repaint] triggers. With
/// [reduceMotion] the clock doesn't pulse (the export still does).
///
/// Only the clock's digits change from frame to frame. The rest is kept as
/// images, drawn again when a shot fires or the overlay or its size changes,
/// and the overlay repaints without the page around it. Images, not pictures:
/// type with soft shadows is slow to draw, and every frame of the page draws
/// a picture anew, also while the overlay stands still (issue #154: under the
/// export's progress it held up the drawing of the export's own images).
class HudOverlay extends StatefulWidget {
  const HudOverlay({
    super.key,
    required this.frame,
    required this.string,
    required this.options,
    required this.labels,
    required this.timeMs,
    this.repaint,
    this.logo,
    this.reduceMotion = false,
  });

  final Size frame;
  final HudString string;
  final HudOptions options;
  final HudLabels labels;
  final int Function() timeMs;
  final Listenable? repaint;
  final ui.Image? logo;
  final bool reduceMotion;

  @override
  State<HudOverlay> createState() => _HudOverlayState();
}

class _HudOverlayState extends State<HudOverlay> {
  final _images = _HudImages();

  // Every rebuild brings a new string, labels and time (they can't be
  // compared), so the images are drawn again; the editor rebuilds on
  // edits, not while it plays.
  @override
  void didUpdateWidget(HudOverlay old) {
    super.didUpdateWidget(old);
    _images.clear();
  }

  @override
  void dispose() {
    _images.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _HudPainter(
            frame: widget.frame,
            string: widget.string,
            options: widget.options,
            labels: widget.labels,
            timeMs: widget.timeMs,
            logo: widget.logo,
            pulse: !widget.reduceMotion,
            images: _images,
            pixelRatio: MediaQuery.devicePixelRatioOf(context),
            repaint: widget.repaint,
          ),
        ),
      ),
    );
  }
}

/// The layers that change only when a shot fires: the corner overlay without
/// the clock's digits (for the shots fired so far), and the end card.
class _HudImages {
  double? _scale;
  _HudImage? _still;
  int? _fired;
  _HudImage? _card;

  /// Lets go of images drawn at another scale: a window that changes size lays
  /// the overlay out and paints it again without rebuilding it.
  void useScale(double scale) {
    if (scale != _scale) clear();
    _scale = scale;
  }

  _HudImage still(int fired, _HudImage Function() draw) {
    if (_still == null || fired != _fired) {
      _still?.dispose();
      _still = draw();
      _fired = fired;
    }
    return _still!;
  }

  _HudImage card(_HudImage Function() draw) => _card ??= draw();

  void clear() {
    _still?.dispose();
    _card?.dispose();
    _still = _card = null;
  }
}

/// What [paint] draws inside [bounds] (both in frame coordinates), as an
/// image with [scale] pixels of the screen for each of the frame's.
class _HudImage {
  factory _HudImage(
      Rect bounds, double scale, void Function(Canvas canvas) paint) {
    // Grown to whole pixels.
    final at = Offset((bounds.left * scale).floorToDouble(),
        (bounds.top * scale).floorToDouble());
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)
      ..translate(-at.dx, -at.dy)
      ..scale(scale));
    final picture = recorder.endRecording();
    final image = picture.toImageSync((bounds.right * scale - at.dx).ceil(),
        (bounds.bottom * scale - at.dy).ceil());
    picture.dispose();
    return _HudImage._(image, at);
  }

  _HudImage._(this._image, this._at);

  final ui.Image _image;
  final Offset _at;

  /// Draws it on [canvas], whose units are the screen's pixels.
  void draw(Canvas canvas, {double opacity = 1}) => canvas.drawImage(
      _image, _at, Paint()..color = Colors.white.withValues(alpha: opacity));

  void dispose() => _image.dispose();
}

class _HudPainter extends CustomPainter {
  _HudPainter({
    required this.frame,
    required this.string,
    required this.options,
    required this.labels,
    required this.timeMs,
    required this.logo,
    required this.pulse,
    required this.images,
    required this.pixelRatio,
    super.repaint,
  });

  final Size frame;
  final HudString string;
  final HudOptions options;
  final HudLabels labels;
  final int Function() timeMs;
  final ui.Image? logo;
  final bool pulse;
  final _HudImages images;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    if (frame.isEmpty || size.isEmpty) return;
    final layout = HudLayout(frame, options);
    final m =
        HudMoment.at(string, timeMs(), endCard: options.endCard, pulse: pulse);
    // In the screen's own pixels, so that the images are drawn 1:1.
    final scale = size.width * pixelRatio / frame.width;
    canvas.scale(1 / pixelRatio);
    images.useScale(scale);
    images
        .still(
          m.fired,
          () => _HudImage(
              layout.shade,
              scale,
              (c) => paintHudStill(c, layout, string, options, m.fired, labels,
                  logo: logo)),
        )
        .draw(canvas);
    canvas
      ..save()
      ..scale(scale);
    paintHudClock(canvas, layout, m);
    canvas.restore();
    if (m.endCard == 0) return;
    images
        .card(() => _HudImage(layout.cardShade, scale,
            (c) => paintEndCard(c, layout, string, labels, logo: logo)))
        .draw(canvas, opacity: m.endCard);
  }

  // A new painter comes only with a rebuilt overlay.
  @override
  bool shouldRepaint(_HudPainter old) => true;
}
