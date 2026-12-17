// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// [data] as a QR code: black on white whatever the theme, with the white
/// margin a camera needs around it. Drawn here from the code's cells; the
/// app has no scanner and asks for no camera (issue #92).
///
/// Shows [tooLong] in its place when [data] does not fit a QR code.
class QrCodeView extends StatefulWidget {
  const QrCodeView({
    super.key,
    required this.data,
    required this.semanticLabel,
    this.tooLong = const SizedBox.shrink(),
  });

  final String data;
  final String semanticLabel;
  final Widget tooLong;

  /// The cells of [data], or null when it holds more than a QR code can.
  /// Tried with the usual error correction first; a long text gets the
  /// lightest one, which leaves more room and bigger cells.
  @visibleForTesting
  static QrImage? imageOf(String data) {
    for (final level in const [
      QrErrorCorrectLevel.medium,
      QrErrorCorrectLevel.low,
    ]) {
      try {
        return QrImage(QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: level,
        ));
      } on InputTooLongException {
        continue;
      }
    }
    return null;
  }

  @override
  State<QrCodeView> createState() => _QrCodeViewState();
}

class _QrCodeViewState extends State<QrCodeView> {
  late QrImage? _image = QrCodeView.imageOf(widget.data);

  @override
  void didUpdateWidget(QrCodeView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _image = QrCodeView.imageOf(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return widget.tooLong;
    return Semantics(
      image: true,
      label: widget.semanticLabel,
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: CustomPaint(painter: _QrPainter(image)),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  /// The white margin on each side, in cells. The standard asks for four.
  static const int _margin = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    final cell = size.shortestSide / (count + 2 * _margin);
    final origin = Offset(
      (size.width - cell * count) / 2,
      (size.height - cell * count) / 2,
    );
    // Hard edges: two cells that meet share one coordinate, so they meet
    // on one pixel line. Smoothed, each would fade out there and leave a
    // grey line between them.
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < count; row++) {
      // One rectangle for each run of dark cells in a row.
      var start = -1;
      for (var col = 0; col <= count; col++) {
        final dark = col < count && image.isDark(row, col);
        if (dark && start < 0) start = col;
        if (!dark && start >= 0) {
          canvas.drawRect(
            Rect.fromLTRB(
              origin.dx + start * cell,
              origin.dy + row * cell,
              origin.dx + col * cell,
              origin.dy + (row + 1) * cell,
            ),
            ink,
          );
          start = -1;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
