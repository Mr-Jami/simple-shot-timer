// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../utils/cancel_token.dart';
import 'clip_exporter.dart';
import 'export_plan.dart';
import 'hud.dart';
import 'hud_painter.dart';

/// Draws an export's overlay images ([renderHudFrames]). A port, so the
/// export can be tested without rasterising.
typedef HudFrameRenderer = Future<List<OverlaySequence>> Function({
  required Directory dir,
  required ExportPlan plan,
  required HudString string,
  required HudOptions options,
  required HudLabels labels,
  ui.Image? logo,
  bool straightAlpha,
  void Function(double fraction)? onProgress,
  CancelToken? cancel,
});

/// One sequence of overlay images: its [folder], where it sits in the frame
/// ([rect]), the clip times of its images, and how to paint one (in frame
/// coordinates).
typedef _Sequence = ({
  String folder,
  ui.Rect rect,
  List<int> times,
  void Function(ui.Canvas canvas, HudMoment moment) paint,
});

/// Draws the overlay images an export of [plan] needs, under [dir]:
///
/// - `still/`: the corner overlay without the clock's digits, one image, and
///   one more for each shot;
/// - `clock/`: the digits; 0.00 before START, then one image per video frame
///   while the clock runs and the last shot ticks;
/// - `card/` (when the end card shows): nothing, then its fade in, one
///   image per frame, until it is fully there; and its fade out when the
///   export runs that long (the whole video).
///
/// The digits have images of their own because all but a few images are
/// theirs: with the rest of the overlay in each, drawing took three times as
/// long and the images twice the storage (issue #154).
///
/// Each image starts half a frame early: frame times arrive rounded, and a
/// frame must never pick up the previous image. Each sits on whole pixels,
/// so the encoder never blends neighbouring ones. Raw RGBA with zlib, not
/// PNG: about six times faster to make; premultiplied unless
/// [straightAlpha] (the exporter's [ClipExporter.straightAlpha]).
/// [onProgress] gets 0..1.
Future<List<OverlaySequence>> renderHudFrames({
  required Directory dir,
  required ExportPlan plan,
  required HudString string,
  required HudOptions options,
  required HudLabels labels,
  ui.Image? logo,
  bool straightAlpha = false,
  void Function(double fraction)? onProgress,
  CancelToken? cancel,
}) async {
  final layout = HudLayout(plan.frame, options);
  final frameMs = 1000 / plan.fps;

  /// Clip times of the frames from [fromMs] up to the first one past
  /// [toMs], so the last image shows the settled state.
  List<int> frames(int fromMs, int toMs) => [
        for (var k = (fromMs / frameMs).ceil(); (k - 1) * frameMs <= toMs; k++)
          (k * frameMs).round(),
      ];

  /// [r] grown to whole pixels, inside the frame.
  ui.Rect whole(ui.Rect r) => ui.Rect.fromLTRB(
          r.left.floorToDouble(),
          r.top.floorToDouble(),
          r.right.ceilToDouble(),
          r.bottom.ceilToDouble())
      .intersect(ui.Offset.zero & plan.frame);

  final running = frames(string.startMs, string.endMs + HudMoment.tickMs);

  /// The first frame of each number of shots fired.
  List<int> shotFrames() {
    final times = <int>[];
    var fired = 0;
    for (final t in running) {
      final now = HudMoment.at(string, t).fired;
      if (now > fired) times.add(t);
      fired = now;
    }
    return times;
  }

  final cardFrom = string.endMs + HudMoment.endCardDelayMs;
  final cardOut = cardFrom + HudMoment.endCardShowMs;
  final sequences = <_Sequence>[
    (
      folder: 'still',
      rect: whole(layout.shade),
      times: [plan.startMs, ...shotFrames()],
      paint: (canvas, m) => paintHudStill(
          canvas, layout, string, options, m.fired, labels,
          logo: logo),
    ),
    (
      folder: 'clock',
      rect: whole(hudClockBounds(layout, string)),
      times: [plan.startMs, ...running],
      paint: (canvas, m) => paintHudClock(canvas, layout, m),
    ),
    if (options.endCard && string.shotCount > 0)
      (
        folder: 'card',
        rect: whole(layout.cardShade),
        times: [
          plan.startMs,
          ...frames(cardFrom, cardFrom + HudMoment.endCardFadeMs),
          if (cardOut < plan.endMs)
            ...frames(cardOut, cardOut + HudMoment.endCardFadeMs),
        ],
        paint: (canvas, m) => paintFaded(canvas, layout.cardShade, m.endCard,
            () => paintEndCard(canvas, layout, string, labels, logo: logo)),
      ),
  ];

  final total = sequences.fold(0, (n, q) => n + q.times.length);
  var done = 0;
  for (final q in sequences) {
    await Directory('${dir.path}/${q.folder}').create(recursive: true);
  }
  await _runAll(
    [
      for (final q in sequences)
        for (final (i, t) in q.times.indexed)
          () async {
            final m = HudMoment.at(string, t, endCard: options.endCard);
            final rgba =
                await _rasterise(q.rect, (c) => q.paint(c, m), straightAlpha);
            await File('${dir.path}/${q.folder}/$i.z')
                .writeAsBytes(await _deflate(rgba));
            onProgress?.call(++done / total);
          },
    ],
    cancel: cancel,
  );
  if (cancel?.isCancelled ?? false) {
    throw const ExportException(ExportError.cancelled);
  }

  final frame = plan.frame;
  return [
    for (final q in sequences)
      OverlaySequence(
        dir: '${dir.path}/${q.folder}',
        width: q.rect.width.ceil(),
        height: q.rect.height.ceil(),
        timesUs: [
          for (final (i, t) in q.times.indexed)
            i == 0
                ? 0
                : math.max(
                    1, ((t - plan.startMs - frameMs / 2) * 1000).round()),
        ],
        x: q.rect.left / frame.width,
        y: q.rect.top / frame.height,
        straightAlpha: straightAlpha,
      ),
  ];
}

/// What [draw] paints (in frame coordinates) inside [rect], as an image in
/// raw RGBA, premultiplied unless [straightAlpha].
Future<Uint8List> _rasterise(
    ui.Rect rect, void Function(ui.Canvas) draw, bool straightAlpha) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder)..translate(-rect.left, -rect.top));
  final picture = recorder.endRecording();
  final image = await picture.toImage(rect.width.ceil(), rect.height.ceil());
  picture.dispose();
  final rgba = await image.toByteData(
      format: straightAlpha
          ? ui.ImageByteFormat.rawStraightRgba
          : ui.ImageByteFormat.rawRgba);
  image.dispose();
  return rgba!.buffer.asUint8List();
}

/// [rgba] compressed with zlib in a worker isolate, so the progress keeps
/// moving while it runs. A function of its own: the isolate gets only the
/// pixels, not whatever else a closure in [renderHudFrames] would hold.
Future<List<int>> _deflate(Uint8List rgba) =>
    Isolate.run(() => ZLibCodec(level: 1).encode(rgba));

/// Runs [jobs] a few at a time: the rasterising and the encoding run off the
/// UI thread, so they overlap. Stops starting new ones once one has failed
/// (on a full storage, thousands more would) or [cancel] fires.
Future<void> _runAll(
  List<Future<void> Function()> jobs, {
  int workers = 4,
  CancelToken? cancel,
}) async {
  var next = 0;
  var failed = false;
  Future<void> worker() async {
    while (next < jobs.length && !failed && !(cancel?.isCancelled ?? false)) {
      try {
        await jobs[next++]();
      } catch (_) {
        failed = true;
        rethrow;
      }
    }
  }

  await Future.wait([for (var w = 0; w < workers; w++) worker()]);
}
