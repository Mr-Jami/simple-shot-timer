// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/services/video/clip_audio_source.dart';
import 'package:simple_shot_timer/services/video/clip_exporter.dart';
import 'package:simple_shot_timer/services/video/export_plan.dart';
import 'package:simple_shot_timer/services/video/hud.dart';
import 'package:simple_shot_timer/services/video/hud_frames.dart';
import 'package:simple_shot_timer/services/video/hud_painter.dart';
import 'package:simple_shot_timer/utils/cancel_token.dart';

void main() {
  // START at 10 s; shots 1.0 and 1.5 s after it; a 640x360 clip at 10 fps
  // keeps the image count small.
  final string = HudString(
    TimerString(
      createdAt: DateTime(2026, 10, 23),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [Shot(index: 0, timeMs: 1000), Shot(index: 1, timeMs: 1500)],
    ),
    startMs: 10000,
  );
  const info = ClipInfo(
      hasAudio: true,
      durationMs: 30000,
      width: 640,
      height: 360,
      frameRate: 10);
  final plan = ExportPlan(string, info, fromMs: 0, toMs: 30000);
  const labels = HudLabels(
    total: 'TOTAL',
    first: 'FIRST',
    average: 'AVERAGE',
    fastest: 'FASTEST',
    shots: 'SHOTS',
    penaltyTemplate: 'Penalty: \u0000s',
    locale: 'en',
  );

  testWidgets('draws a still per shot, a clock per frame, and the card fade',
      (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      final dir = await Directory.systemTemp.createTemp('hud_frames');
      addTearDown(() => dir.delete(recursive: true));
      final progress = <double>[];
      final sequences = await renderHudFrames(
        dir: dir,
        plan: plan,
        string: string,
        options: const HudOptions(),
        labels: labels,
        onProgress: progress.add,
      );
      final [still, clock, card] = sequences;

      // Before the first shot, then one from each shot's frame on (11.0 and
      // 11.5 s), as early as the clock's image of that frame.
      expect(still.timesUs,
          [0, (11000 - 7000 - 50) * 1000, (11500 - 7000 - 50) * 1000]);
      expect(clock.timesUs, containsAll(still.timesUs));

      // 0.00, then frames from START (10.0 s) to the first past the last
      // shot's tick (11.62 s), each half a frame (50 ms) early.
      expect(clock.timesUs.first, 0);
      expect(clock.timesUs[1], (10000 - 7000 - 50) * 1000);
      expect(clock.timesUs, hasLength(1 + 18));
      for (var i = 1; i < clock.timesUs.length; i++) {
        expect(clock.timesUs[i], greaterThan(clock.timesUs[i - 1]));
      }
      // Nothing, then the fade from 12.0 s to 12.3 s and one more.
      expect(card.timesUs.first, 0);
      expect(card.timesUs, hasLength(1 + 5));

      for (final s in sequences) {
        final images = Directory(s.dir).listSync().whereType<File>().toList();
        expect(images, hasLength(s.timesUs.length));
        final pixels = zlib.decode(File('${s.dir}/0.z').readAsBytesSync());
        expect(pixels, hasLength(s.width * s.height * 4));
        // Inside the frame, the room for the soft shadow too.
        expect(s.x, greaterThanOrEqualTo(0));
        expect(s.y, greaterThanOrEqualTo(0));
        expect(s.x * 640 + s.width, lessThanOrEqualTo(641));
        expect(s.y * 360 + s.height, lessThanOrEqualTo(361));
      }
      expect(card.x * 640 + card.width / 2, closeTo(320, 1));
      expect(progress.last, 1);
    });
  });

  testWidgets('every corner draws its overlay, on whole pixels',
      (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      for (final corner in HudCorner.values) {
        final dir = await Directory.systemTemp.createTemp('hud_frames');
        addTearDown(() => dir.delete(recursive: true));
        final sequences = await renderHudFrames(
          dir: dir,
          plan: plan,
          string: string,
          options: HudOptions(corner: corner),
          labels: labels,
        );
        for (final s in sequences) {
          expect(s.x * 640, closeTo((s.x * 640).roundToDouble(), 1e-6));
          expect(s.y * 360, closeTo((s.y * 360).roundToDouble(), 1e-6));
        }
        final [still, clock, _] = sequences;
        for (final s in [still, clock]) {
          final pixels = zlib.decode(File('${s.dir}/0.z').readAsBytesSync());
          final drawn = [for (var i = 3; i < pixels.length; i += 4) pixels[i]]
              .where((a) => a > 0)
              .length;
          expect(drawn, greaterThan(100), reason: '$corner ${s.dir}');
        }
      }
    });
  });

  testWidgets('a 9:16 export keeps the overlay clear of the apps\' buttons',
      (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      const tall = ClipInfo(
          hasAudio: true,
          durationMs: 30000,
          width: 360,
          height: 640,
          frameRate: 10);
      final dir = await Directory.systemTemp.createTemp('hud_frames');
      addTearDown(() => dir.delete(recursive: true));
      final [_, clock, card] = await renderHudFrames(
        dir: dir,
        plan: ExportPlan(string, tall, fromMs: 0, toMs: 30000),
        string: string,
        options: const HudOptions(
            corner: HudCorner.bottomRight, clearOfButtons: true),
        labels: labels,
      );
      // The image holds the digits and a unit (18 px) around them for the
      // type's shadow, on whole pixels. The box ends 20 % from the bottom
      // and 15 % from the right: the digits reach 0.04 of their height (2.9
      // units) past that at the right, and stand above the mark (0.62 units)
      // and its gap (0.5).
      expect(clock.x * 360 + clock.width,
          closeTo(360 * 0.85 + 0.04 * 2.9 * 18 + 18, 1));
      expect(clock.y * 640 + clock.height,
          closeTo(640 * 0.8 - (0.62 + 0.5) * 18 + 18, 1));
      // The end card where it always is.
      expect(card.x * 360 + card.width / 2, closeTo(180, 1));
    });
  });

  testWidgets('one image that fails stops the rest', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      final dir = await Directory.systemTemp.createTemp('hud_frames');
      addTearDown(() => dir.delete(recursive: true));
      var drawn = 0;
      await expectLater(
        renderHudFrames(
          dir: dir,
          plan: plan,
          string: string,
          options: const HudOptions(),
          labels: labels,
          onProgress: (_) {
            if (++drawn == 1) throw const FileSystemException('storage full');
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      // Those already begun, a few at a time, of 28.
      expect(drawn, lessThan(8));
    });
  });

  testWidgets('a cancel stops the drawing', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      final dir = await Directory.systemTemp.createTemp('hud_frames');
      addTearDown(() => dir.delete(recursive: true));
      final cancel = CancelToken();
      var drawn = 0;
      await expectLater(
        renderHudFrames(
          dir: dir,
          plan: plan,
          string: string,
          options: const HudOptions(),
          labels: labels,
          onProgress: (_) {
            drawn++;
            cancel.cancel();
          },
          cancel: cancel,
        ),
        throwsA(isA<ExportException>()
            .having((e) => e.error, 'error', ExportError.cancelled)),
      );
      expect(drawn, lessThan(8));
    });
  });

  testWidgets('straight alpha when the exporter takes it', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      for (final straight in [false, true]) {
        final dir = await Directory.systemTemp.createTemp('hud_frames');
        addTearDown(() => dir.delete(recursive: true));
        final [_, clock, _] = await renderHudFrames(
          dir: dir,
          plan: plan,
          string: string,
          options: const HudOptions(),
          labels: labels,
          straightAlpha: straight,
        );
        expect(clock.straightAlpha, straight);
        final last = clock.timesUs.length - 1;
        final pixels =
            zlib.decode(File('${clock.dir}/$last.z').readAsBytesSync());
        // Premultiplied, no colour channel exceeds alpha; straight, the
        // edges of white and yellow do.
        var brighter = 0;
        for (var i = 0; i < pixels.length; i += 4) {
          final colour =
              [pixels[i], pixels[i + 1], pixels[i + 2]].reduce(math.max);
          if (colour > pixels[i + 3] + 2) brighter++;
        }
        expect(brighter > 0, straight, reason: 'straight: $straight');
      }
    });
  });

  testWidgets('the whole video also fades the card out, to nothing',
      (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('en');
      final dir = await Directory.systemTemp.createTemp('hud_frames');
      addTearDown(() => dir.delete(recursive: true));
      final [_, clock, card] = await renderHudFrames(
        dir: dir,
        plan: ExportPlan.whole(info),
        string: string,
        options: const HudOptions(),
        labels: labels,
      );

      // Clip time is output time: 0.00 from 0, START at 10 s.
      expect(clock.timesUs[1], (10000 - 50) * 1000);
      expect(clock.timesUs, hasLength(1 + 18));
      // Nothing, the fade in, then the fade out from 16.0 s to 16.3 s and
      // one more.
      expect(card.timesUs, hasLength(1 + 5 + 5));
      expect(card.timesUs[6], (16000 - 50) * 1000);
      final last = card.timesUs.length - 1;
      final pixels = zlib.decode(File('${card.dir}/$last.z').readAsBytesSync());
      expect(pixels.every((b) => b == 0), isTrue);
      final shown = zlib.decode(File('${card.dir}/5.z').readAsBytesSync());
      expect(shown.any((b) => b != 0), isTrue);
    });
  });
}
