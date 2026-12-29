// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../../models/enums.dart';
import '../../models/timer_string.dart';

/// The video overlay's choices: what it shows, where, whether the end card
/// follows the last shot, and whether the corner overlay keeps clear of the
/// buttons Reels, Shorts and TikTok draw over a tall video.
class HudOptions {
  const HudOptions({
    this.style = HudStyle.splits,
    this.corner = HudCorner.topLeft,
    this.endCard = true,
    this.clearOfButtons = false,
  });

  final HudStyle style;
  final HudCorner corner;
  final bool endCard;

  /// Only tall frames heed it ([HudLayout.isTall]).
  final bool clearOfButtons;

  @override
  bool operator ==(Object other) =>
      other is HudOptions &&
      other.style == style &&
      other.corner == corner &&
      other.endCard == endCard &&
      other.clearOfButtons == clearOfButtons;

  @override
  int get hashCode => Object.hash(style, corner, endCard, clearOfButtons);
}

/// A string as the overlay tells it: [string]'s shots (times from START)
/// placed in a clip whose START is at [startMs].
class HudString {
  const HudString(this.string, {required this.startMs});

  final TimerString string;
  final int startMs;

  int get shotCount => string.shots.length;

  /// Shot [i] in clip time.
  int shotMs(int i) => startMs + string.shots[i].timeMs;

  /// The last shot in clip time: where the clock stops.
  int get endMs => shotCount == 0 ? startMs : shotMs(shotCount - 1);

  /// The split of shot [i]: from START for the first.
  int splitMs(int i) =>
      string.shots[i].timeMs - (i == 0 ? 0 : string.shots[i - 1].timeMs);

  /// When the string was shot: the recording date if the file says.
  DateTime get date => (string.videoRecordedAt ?? string.createdAt).toLocal();
}

/// What the overlay shows at one moment of the clip.
class HudMoment {
  const HudMoment({
    required this.clockMs,
    required this.fired,
    this.tick = 1,
    this.endCard = 0,
  });

  /// The shot tick: the clock grows by [tickGrowth] and back over 120 ms,
  /// the timing of the timer's big number (`kMotionTick`), twice its size
  /// because it is seen small, over a video.
  static const int tickMs = 120;
  static const double tickGrowth = 0.06;
  static const int endCardDelayMs = 500;
  static const int endCardFadeMs = 300;

  /// From the end card's first frame to its fade out: past the end of a
  /// string's export, so only the whole video shows it go.
  static const int endCardShowMs = 4000;

  /// How long before the end card's fade in a preview goes there
  /// ([whereSeen]): after the last shot, so that one isn't heard again.
  static const int endCardLeadMs = 200;

  /// At clip time [ms]: the clock reads 0 before START, runs, and stops on
  /// the last shot; each shot pulses it for [tickMs] unless [pulse] is off
  /// (the preview under reduced motion); the end card fades in
  /// [endCardDelayMs] after the last shot and out [endCardShowMs] later.
  factory HudMoment.at(
    HudString s,
    int ms, {
    bool endCard = true,
    bool pulse = true,
  }) {
    var fired = 0;
    while (fired < s.shotCount && s.shotMs(fired) <= ms) {
      fired++;
    }
    var tick = 1.0;
    if (pulse && fired > 0) {
      final since = ms - s.shotMs(fired - 1);
      if (since < tickMs) {
        tick = 1 + tickGrowth * math.sin(math.pi * since / tickMs);
      }
    }
    var card = 0.0;
    if (endCard && s.shotCount > 0) {
      final shown = ms - s.endMs - endCardDelayMs;
      card = (math.min(shown, endCardShowMs + endCardFadeMs - shown) /
              endCardFadeMs)
          .clamp(0.0, 1.0)
          .toDouble();
    }
    return HudMoment(
      clockMs: (ms.clamp(s.startMs, s.endMs) - s.startMs).toInt(),
      fired: fired,
      tick: tick,
      endCard: card,
    );
  }

  /// Where a preview at clip time [ms] has to go to show a change of the
  /// overlay's choices from [before] to [now]. Once the end card is turned
  /// on: to just before it. For another style, as long as no shot has fired:
  /// to the middle of the string, as only the splits tell the styles apart.
  /// Null for any other change: it shows at once.
  static int? whereSeen(
      HudString s, HudOptions before, HudOptions now, int ms) {
    if (now.endCard && !before.endCard) {
      return s.endMs + endCardDelayMs - endCardLeadMs;
    }
    if (now.style != before.style && s.shotCount > 0 && ms < s.shotMs(0)) {
      return s.shotMs(s.shotCount ~/ 2);
    }
    return null;
  }

  final int clockMs;

  /// Shots fired so far.
  final int fired;

  /// The clock's scale.
  final double tick;

  /// The end card's opacity, 0..1.
  final double endCard;
}

/// Where the overlay goes in a video frame of [frame] pixels (upright), in
/// units of the short side ÷ 20, so it looks the same at any resolution.
/// The corner overlay keeps the same margin in every corner. Tall frames
/// (9:16) keep the end card out of the bottom fifth, where Reels, Shorts
/// and TikTok draw their own captions; with [HudOptions.clearOfButtons]
/// the corner overlay stays out of their way too ([clearOfButtons]).
class HudLayout {
  factory HudLayout(Size frame, HudOptions options) {
    final unit = frame.shortestSide / 20;
    final tall = isTall(frame);
    final margin = marginUnits * unit;
    final size = boxSize(unit, options.style);
    final right = options.corner == HudCorner.topRight ||
        options.corner == HudCorner.bottomRight;
    final bottom = options.corner == HudCorner.bottomLeft ||
        options.corner == HudCorner.bottomRight;
    final clear = tall && options.clearOfButtons;
    final room =
        clear ? clearOfButtons(frame) : (Offset.zero & frame).deflate(margin);
    final left = right ? room.right - size.width : room.left;
    final top = bottom ? room.bottom - size.height : room.top;

    // The end card in the middle; on tall frames, of the part above the
    // bottom fifth. Where that would cover the corner overlay (narrow
    // frames), it moves into the room beside it, above or below. Clear of
    // the buttons the overlay sits nearer the middle, so there the card
    // also moves when it would come closer than the margin: its shade
    // reaches further than the card.
    final box = Rect.fromLTWH(left, top, size.width, size.height);
    final cardWidth = math.min(cardUnits.width * unit, frame.width * 0.9);
    final cardHeight = cardUnits.height * unit;
    final usable = tall ? frame.height * 4 / 5 : frame.height;
    var card = Rect.fromLTWH(
      (frame.width - cardWidth) / 2,
      (usable - cardHeight) / 2,
      cardWidth,
      cardHeight,
    );
    if ((clear ? card.inflate(margin) : card).overlaps(box)) {
      final cardTop = bottom
          ? math.max(margin, box.top - margin - cardHeight)
          : math.min(box.bottom + margin, usable - margin - cardHeight);
      card = Rect.fromLTWH(card.left, cardTop, cardWidth, cardHeight);
    }
    final whole = Offset.zero & frame;
    final corner =
        Offset(right ? box.right : box.left, bottom ? box.bottom : box.top);
    // From the corner in: the mark, a gap, then the clock under its label.
    const brand = brandUnits + brandGapUnits;
    final clock = Rect.fromLTWH(
      box.left,
      bottom
          ? box.bottom - (brand + clockUnits) * unit
          : box.top + (brand + labelUnits + labelGapUnits) * unit,
      box.width,
      clockUnits * unit,
    );
    return HudLayout._(
      frame: frame,
      unit: unit,
      box: box,
      clock: clock,
      card: card,
      shadeCentre: corner,
      shade: Rect.fromCircle(center: corner, radius: shadeUnits * unit)
          .intersect(whole),
      cardShade: card.inflate(cardShadeUnits * unit).intersect(whole),
      alignRight: right,
      alignBottom: bottom,
    );
  }

  const HudLayout._({
    required this.frame,
    required this.unit,
    required this.box,
    required this.clock,
    required this.card,
    required this.shadeCentre,
    required this.shade,
    required this.cardShade,
    required this.alignRight,
    required this.alignBottom,
  });

  // In units: the box's margin and width, then its rows from the corner out
  // (the mark and name; the label over the clock; the Full style's line;
  // five splits), the corner's shade, then the end card and its shade.
  static const double marginUnits = 0.8;
  static const double widthUnits = 9;
  static const double brandUnits = 0.62;
  static const double brandGapUnits = 0.5;
  static const double labelUnits = 0.4;
  static const double labelGapUnits = 0.15;
  static const double clockUnits = 2.9;
  static const double lineUnits = 0.9;
  static const double splitsGapUnits = 0.35;
  static const double splitUnits = 0.82;
  static const int splits = 5;
  static const double shadeUnits = 13;
  static const Size cardUnits = Size(13, 8.4);
  static const double cardShadeUnits = 3.6;

  // What the apps cover of a 9:16 video, as parts of its height (top and
  // bottom) and width (right). None of them publishes these for plain
  // posts and creator guides differ, so they are on the roomy side of
  // what most guides give: 250, 384 and 162 px of 1080 x 1920. The bottom
  // is the fifth the end card keeps out of too.
  static const double coveredTop = 0.13;
  static const double coveredBottom = 0.2;
  static const double coveredRight = 0.15;

  /// Whether [frame] is tall enough (9:16 and the like) for Reels, Shorts
  /// and TikTok to show it full screen, under their own controls.
  static bool isTall(Size frame) => frame.height >= frame.width * 1.6;

  /// The part of a tall [frame] those apps leave free: below their header,
  /// above the caption and beside the column of buttons on the right; on
  /// the left only the usual margin. A frame taller than 9:16 may be shown
  /// cropped to its middle 9:16, so the top and bottom are measured there.
  static Rect clearOfButtons(Size frame) {
    final shown = math.min(frame.height, frame.width * 16 / 9);
    final cropped = (frame.height - shown) / 2;
    return Rect.fromLTRB(
      marginUnits * frame.shortestSide / 20,
      cropped + coveredTop * shown,
      frame.width * (1 - coveredRight),
      frame.height - cropped - coveredBottom * shown,
    );
  }

  final Size frame;
  final double unit;

  /// The corner overlay: mark and name, clock, splits.
  final Rect box;

  /// The row of the clock's digits in [box]. A long time can reach past it.
  final Rect clock;

  /// The end card.
  final Rect card;

  /// The soft shade behind the corner overlay: dark at [shadeCentre], the
  /// box's corner in the frame's, gone [shadeUnits] away; [shade] holds it.
  final Offset shadeCentre;
  final Rect shade;

  /// The end card with the soft dark field around it.
  final Rect cardShade;

  /// Content hugs the box's right edge (right corners).
  final bool alignRight;

  /// Rows stack up from the box's bottom edge (bottom corners).
  final bool alignBottom;

  static Size boxSize(double unit, HudStyle style) {
    var height =
        brandUnits + brandGapUnits + labelUnits + labelGapUnits + clockUnits;
    if (style == HudStyle.full) height += lineUnits;
    if (style != HudStyle.clock) height += splitsGapUnits + splits * splitUnits;
    return Size(widthUnits * unit, height * unit);
  }
}
