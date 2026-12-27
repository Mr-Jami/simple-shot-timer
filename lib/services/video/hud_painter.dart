// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../models/enums.dart';
import '../../utils/time_format.dart';
import 'hud.dart';

/// The brand yellow. The overlay always wears the brand, never the app's
/// monochrome theme.
const hudYellow = Color(0xFFFEE036);
const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);
const _dimWhite = Color(0xB3FFFFFF);

/// The overlay's words in the app's language (`BuildContext.hudLabels`
/// makes them). The name stays English: it is the app's.
class HudLabels {
  const HudLabels({
    required this.total,
    required this.first,
    required this.average,
    required this.fastest,
    required this.shots,
    required this.penaltyTemplate,
    required this.locale,
  });

  /// Stands in for the seconds in [penaltyTemplate].
  static const placeholder = '\u0000';

  final String total;
  final String first;
  final String average;
  final String fastest;
  final String shots;

  /// "Penalty: …s", with [placeholder] for the seconds.
  final String penaltyTemplate;

  /// For the end card's date.
  final String locale;

  String penalty(int ms) =>
      penaltyTemplate.replaceFirst(placeholder, formatSeconds(ms));
}

// The look: white type with a soft shadow on a soft shade, no boxes, the
// brand yellow for the mark, the labels and one rule; like the stats on a
// sports app's share card.

// The overlay comes in three layers, painted one over the other, all in
// frame coordinates: paintHudStill, which changes only when a shot fires;
// paintHudClock, which changes with every frame; and paintEndCard. The
// preview and the export keep the first and the last as images, so that a
// frame costs them no more than the clock's few digits.

/// Paints the corner overlay without the clock's digits, inside
/// [HudLayout.shade], as it is after [fired] shots: the shade, the mark and
/// name and the TOTAL label; for [HudStyle.full] the shots and the first
/// shot; and for every style but [HudStyle.clock] the newest splits beside a
/// yellow rule. The rows run from the corner out, so in bottom corners they
/// stack upwards and the mark sits in the corner there too.
void paintHudStill(
  Canvas canvas,
  HudLayout layout,
  HudString s,
  HudOptions options,
  int fired,
  HudLabels labels, {
  ui.Image? logo,
}) {
  _paintShade(canvas, layout);
  final u = layout.unit;
  var fromCorner = 0.0;

  /// The top of the next row, [units] high.
  double row(double units) {
    final top = layout.alignBottom
        ? layout.box.height - fromCorner - units * u
        : fromCorner;
    fromCorner += units * u;
    return top;
  }

  canvas
    ..save()
    ..translate(layout.box.left, layout.box.top);
  _paintBrand(canvas, layout, logo, row(HudLayout.brandUnits));
  row(HudLayout.brandGapUnits);
  _paintClockLabel(
      canvas,
      layout,
      labels,
      row(HudLayout.labelUnits +
          HudLayout.labelGapUnits +
          HudLayout.clockUnits));
  if (options.style == HudStyle.full) {
    _paintLine(canvas, layout, s, fired, labels, row(HudLayout.lineUnits));
  }
  if (options.style != HudStyle.clock) {
    _paintSplits(canvas, layout, s, fired, row);
  }
  canvas.restore();
}

/// Paints the clock's digits over [paintHudStill]: in [HudLayout.clock],
/// pulsing on each shot around their outer edge (the side the box hugs) at
/// the baseline.
void paintHudClock(Canvas canvas, HudLayout layout, HudMoment m) {
  final text = _clockText(layout, m.clockMs);
  final at = _clockAt(layout, text.width);
  final pivot = Offset(
      layout.alignRight ? at.dx + text.width : at.dx, layout.clock.bottom);
  canvas
    ..save()
    ..translate(pivot.dx, pivot.dy)
    ..scale(m.tick)
    ..translate(-pivot.dx, -pivot.dy);
  _paintText(canvas, text, at);
  text.dispose();
  canvas.restore();
}

/// What [paintHudClock] covers at most while [s] runs: the last time is the
/// widest, as all digits are, at the height of its tick, and a unit around
/// it for the soft shadow.
Rect hudClockBounds(HudLayout layout, HudString s) {
  final text = _clockText(layout, s.endMs - s.startMs);
  final at = _clockAt(layout, text.width);
  const grown = 1 + HudMoment.tickGrowth;
  final size = Size(text.width * grown, layout.clock.height * grown);
  final left = layout.alignRight ? at.dx + text.width - size.width : at.dx;
  text.dispose();
  return (Offset(left, layout.clock.bottom - size.height) & size)
      .inflate(layout.unit);
}

TextPainter _clockText(HudLayout layout, int ms) =>
    _layout(formatSeconds(ms), _numberStyle(layout.clock.height, layout.unit));

/// The top left of the clock's digits, [width] wide: a little out from their
/// row, as big digits stand a little in from their box and should line up
/// with the label.
Offset _clockAt(HudLayout layout, double width) {
  final inset = 0.04 * layout.clock.height;
  return Offset(
    layout.alignRight
        ? layout.clock.right - width + inset
        : layout.clock.left - inset,
    layout.clock.top,
  );
}

/// The soft shade behind the corner overlay ([HudLayout.shade]): dark in the
/// corner, gone further out, so white type reads over bright footage too.
void _paintShade(Canvas canvas, HudLayout layout) {
  canvas.drawRect(
    layout.shade,
    Paint()
      ..shader = ui.Gradient.radial(
        layout.shadeCentre,
        HudLayout.shadeUnits * layout.unit,
        // Eased out, so its edge never shows on a bright picture.
        [
          for (final alpha in const [0.7, 0.58, 0.38, 0.17, 0.05, 0.0])
            _black.withValues(alpha: alpha),
        ],
        const [0, 0.25, 0.5, 0.72, 0.88, 1],
      ),
  );
}

/// The newest splits of the [fired] shots, the newest next to the clock,
/// beside a yellow rule; [row] places each.
void _paintSplits(
  Canvas canvas,
  HudLayout layout,
  HudString s,
  int fired,
  double Function(double units) row,
) {
  final u = layout.unit;
  final shown = math.min(fired, HudLayout.splits);
  if (shown == 0) return;
  row(HudLayout.splitsGapUnits);
  final tops = [for (var i = 0; i < shown; i++) row(HudLayout.splitUnits)];
  final first = tops.reduce(math.min);
  final last = tops.reduce(math.max) + HudLayout.splitUnits * u;
  final ruleWidth = 0.08 * u;
  canvas.drawRect(
    Rect.fromLTRB(_x(layout, ruleWidth), first + 0.1 * u,
        _x(layout, ruleWidth) + ruleWidth, last - 0.1 * u),
    Paint()..color = hudYellow,
  );
  for (var age = 0; age < shown; age++) {
    _paintSplit(canvas, layout, s, fired - age, age, tops[age]);
  }
}

/// Runs [paint], which stays inside [bounds], at [opacity] (the end card's
/// fade): through a layer while it fades, straight once it is fully there.
void paintFaded(
    Canvas canvas, Rect bounds, double opacity, void Function() paint) {
  if (opacity <= 0) return;
  final fading = opacity < 1;
  if (fading) {
    canvas.saveLayer(
        bounds, Paint()..color = _white.withValues(alpha: opacity));
  }
  paint();
  if (fading) canvas.restore();
}

/// Paints the end card in frame coordinates, on a soft dark field inside
/// [HudLayout.cardShade]: TOTAL large, then first, average, fastest and
/// shots, then the label, the date and any penalty, then the name. Its fade
/// is [paintFaded]'s.
void paintEndCard(
  Canvas canvas,
  HudLayout layout,
  HudString s,
  HudLabels labels, {
  ui.Image? logo,
}) {
  final u = layout.unit;
  final card = layout.card;
  canvas.drawRRect(
    RRect.fromRectAndRadius(card.inflate(0.6 * u), Radius.circular(1.2 * u)),
    Paint()
      ..color = _black.withValues(alpha: 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, u),
  );
  final string = s.string;
  final cx = card.center.dx;
  final inner = card.width - 1.4 * u;
  _paintCentred(canvas, labels.total, cx, card.top + 0.2 * u, inner,
      _labelStyle(0.5 * u, hudYellow).copyWith(letterSpacing: 0.25 * u));
  _paintCentred(canvas, formatSeconds(string.totalTimeMs), cx,
      card.top + 0.95 * u, inner, _numberStyle(3.4 * u, u));

  // Four columns of smaller stats.
  String time(int? ms) => ms == null ? '–' : formatSeconds(ms);
  final stats = [
    (labels.first, time(string.firstShotMs)),
    (labels.average, time(string.averageSplitMs)),
    (labels.fastest, time(string.fastestSplitMs)),
    (labels.shots, '${string.shotCount}'),
  ];
  final column = card.width / stats.length;
  final top = card.top + 4.9 * u;
  for (final (i, (label, value)) in stats.indexed) {
    final centre = card.left + (i + 0.5) * column;
    _paintCentred(canvas, label, centre, top, column - 0.3 * u,
        _labelStyle(0.34 * u, _dimWhite));
    _paintCentred(canvas, value, centre, top + 0.55 * u, column - 0.3 * u,
        _numberStyle(0.95 * u, u));
    if (i > 0) {
      canvas.drawRect(
        Rect.fromLTWH(
            card.left + i * column, top, math.max(1, 0.03 * u), 1.5 * u),
        Paint()..color = _white.withValues(alpha: 0.2),
      );
    }
  }

  final parts = [
    if (string.label?.isNotEmpty ?? false) string.label!,
    DateFormat.yMMMd(labels.locale).format(s.date),
    if (string.penaltyMs > 0) labels.penalty(string.penaltyMs),
  ];
  _paintCentred(canvas, parts.join('  ·  '), cx, card.top + 6.85 * u, inner,
      TextStyle(fontSize: 0.42 * u, color: _dimWhite, shadows: _soft(u)));

  // The mark and the name, centred at the foot.
  final mark = 0.5 * u;
  final name = _layout('SIMPLE SHOT TIMER', _nameStyle(0.34 * u, u));
  final gap = logo == null ? 0.0 : mark + 0.25 * u;
  final left = cx - (gap + name.width) / 2;
  final y = card.top + 7.6 * u;
  if (logo != null) {
    _paintMark(canvas, logo, Rect.fromLTWH(left, y, mark, mark));
  }
  _paintText(canvas, name, Offset(left + gap, y + (mark - name.height) / 2));
  name.dispose();
}

// The box's rows, each at the top [y] paintHudStill gives it, with the box's
// top left at the canvas origin. [_x] places a row left or right.

/// Left in left corners, right in right corners.
double _x(HudLayout layout, double width) =>
    layout.alignRight ? layout.box.width - width : 0;

/// The mark in yellow and the name, the mark at the outer edge.
void _paintBrand(Canvas canvas, HudLayout layout, ui.Image? logo, double y) {
  final u = layout.unit;
  final mark = HudLayout.brandUnits * u;
  final name = _layout('SIMPLE SHOT TIMER', _nameStyle(0.46 * u, u));
  final gap = logo == null ? 0.0 : mark + 0.23 * u;
  final width = math.min(layout.box.width, gap + name.width);
  final x = _x(layout, width);
  if (logo != null) {
    final markX = layout.alignRight ? x + width - mark : x;
    _paintMark(canvas, logo, Rect.fromLTWH(markX, y, mark, mark));
  }
  final nameX = layout.alignRight ? x : x + gap;
  _paintText(canvas, name, Offset(nameX, y + (mark - name.height) / 2));
  name.dispose();
}

/// The TOTAL label at the top of the clock's row.
void _paintClockLabel(
    Canvas canvas, HudLayout layout, HudLabels labels, double y) {
  final label =
      _layout(labels.total, _labelStyle(0.36 * layout.unit, hudYellow));
  _paintText(canvas, label, Offset(_x(layout, label.width), y));
  label.dispose();
}

/// [HudStyle.full]'s line: shots so far and the first shot.
void _paintLine(
  Canvas canvas,
  HudLayout layout,
  HudString s,
  int fired,
  HudLabels labels,
  double y,
) {
  final u = layout.unit;
  final first = fired > 0 ? formatSeconds(s.string.shots.first.timeMs) : '–';
  final label = _labelStyle(0.34 * u, _dimWhite);
  final value = _numberStyle(0.62 * u, u);
  final line = TextPainter(
    text: TextSpan(children: [
      TextSpan(text: '${labels.shots}  ', style: label),
      TextSpan(text: '$fired', style: value),
      TextSpan(text: '     ${labels.first}  ', style: label),
      TextSpan(text: first, style: value),
    ]),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  _paintText(canvas, line, Offset(_x(layout, line.width), y + 0.15 * u));
  line.dispose();
}

/// Shot [n]'s split, [age] shots old: the newest larger, older ones fading
/// from 90 to 60 %. Beside the rule: its number, then the split.
void _paintSplit(
  Canvas canvas,
  HudLayout layout,
  HudString s,
  int n,
  int age,
  double y,
) {
  final u = layout.unit;
  final newest = age == 0;
  final opacity = newest ? 1.0 : 0.9 - 0.3 * (age - 1) / (HudLayout.splits - 2);
  final mid = y + HudLayout.splitUnits * u / 2;
  final number = _layout(
      '#$n', _labelStyle(0.38 * u, _white.withValues(alpha: 0.75 * opacity)));
  final split = _layout(
    formatSeconds(s.splitMs(n - 1)),
    _numberStyle(newest ? 0.8 * u : 0.64 * u, u)
        .copyWith(color: _white.withValues(alpha: opacity)),
  );
  final right = layout.alignRight;
  final w = layout.box.width;
  _paintText(
      canvas,
      number,
      Offset(right ? w - 0.42 * u - number.width : 0.42 * u,
          mid - number.height / 2));
  _paintText(
      canvas,
      split,
      Offset(right ? w - 1.45 * u - split.width : 1.45 * u,
          mid - split.height / 2));
  number.dispose();
  split.dispose();
}

void _paintMark(Canvas canvas, ui.Image logo, Rect at) => canvas.drawImageRect(
      logo,
      Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
      at,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = const ColorFilter.mode(hudYellow, BlendMode.srcIn),
    );

/// Paints [p] at [at], its styles' shadows first. Each shadow is a pass of
/// the same text through a blurred paint: that blur scales with the canvas,
/// so the preview (the export's layout drawn smaller) looks like the export,
/// where TextStyle.shadows would blur in screen pixels, up to four times too
/// wide in the preview. The overlay's shadows have no offset.
void _paintText(Canvas canvas, TextPainter p, Offset at) {
  final span = p.text!;
  var passes = 0;
  span.visitChildren((child) {
    passes = math.max(passes, child.style?.shadows?.length ?? 0);
    return true;
  });
  for (var i = 0; i < passes; i++) {
    final pass = TextPainter(
      text: _restyled(span, (style) {
        final shadows = style?.shadows ?? const <Shadow>[];
        final shadow = i < shadows.length ? shadows[i] : null;
        return (style ?? const TextStyle()).copyWith(
          shadows: const [],
          foreground: Paint()
            ..color = shadow?.color ?? const Color(0x00000000)
            ..maskFilter = shadow == null
                ? null
                : MaskFilter.blur(BlurStyle.normal, shadow.blurSigma),
        );
      }),
      textDirection: p.textDirection,
      maxLines: p.maxLines,
    )..layout();
    pass.paint(canvas, at);
    pass.dispose();
  }
  final plain = TextPainter(
    text: _restyled(span, (style) => style?.copyWith(shadows: const [])),
    textDirection: p.textDirection,
    maxLines: p.maxLines,
  )..layout();
  plain.paint(canvas, at);
  plain.dispose();
}

/// [span] with every style [restyle]d.
InlineSpan _restyled(InlineSpan span, TextStyle? Function(TextStyle?) restyle) {
  final text = span as TextSpan;
  return TextSpan(
    text: text.text,
    style: restyle(text.style),
    children: [
      for (final child in text.children ?? const <InlineSpan>[])
        _restyled(child, restyle),
    ],
  );
}

/// A soft shadow under white type, instead of an outline: readable over any
/// picture without looking stamped on.
List<Shadow> _soft(double u) => [
      Shadow(color: _black.withValues(alpha: 0.55), blurRadius: 0.35 * u),
      Shadow(color: _black.withValues(alpha: 0.35), blurRadius: 0.08 * u),
    ];

TextStyle _nameStyle(double size, double u) => TextStyle(
      fontFamily: 'Montserrat',
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      fontSize: size,
      color: _white,
      height: 1.0,
      letterSpacing: 0.04 * size,
      shadows: _soft(u),
    );

/// Small capitals, spaced out.
TextStyle _labelStyle(double size, Color color) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: color,
      height: 1.0,
      letterSpacing: 0.12 * size,
      shadows: [
        Shadow(color: _black.withValues(alpha: 0.6), blurRadius: 0.6 * size),
      ],
    );

TextStyle _numberStyle(double size, double u) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: _white,
      height: 1.0,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
      shadows: _soft(u),
    );

/// [text] laid out in [style]; with [maxWidth], shrunk to fit on one line.
TextPainter _layout(String text, TextStyle style, {double? maxWidth}) {
  TextPainter make(TextStyle s) => TextPainter(
        text: TextSpan(text: text, style: s),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
  final painter = make(style);
  if (maxWidth == null || painter.width <= maxWidth) return painter;
  final size = style.fontSize! * maxWidth / painter.width;
  painter.dispose();
  return make(style.copyWith(
    fontSize: size,
    letterSpacing: style.letterSpacing == null
        ? null
        : style.letterSpacing! * size / style.fontSize!,
  ));
}

/// [text] centred on [centreX] at [y], at most [maxWidth] wide. Returns its
/// height.
double _paintCentred(
  Canvas canvas,
  String text,
  double centreX,
  double y,
  double maxWidth,
  TextStyle style,
) {
  final p = _layout(text, style, maxWidth: maxWidth);
  _paintText(canvas, p, Offset(centreX - p.width / 2, y));
  final height = p.height;
  p.dispose();
  return height;
}
