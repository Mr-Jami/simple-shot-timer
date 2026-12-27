// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/app_busy_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/video_export_provider.dart';
import 'package:simple_shot_timer/providers/video_providers.dart';
import 'package:simple_shot_timer/screens/video_export_dialog.dart';
import 'package:simple_shot_timer/services/timer_ports.dart';
import 'package:simple_shot_timer/services/video/analyzed_clip.dart';
import 'package:simple_shot_timer/services/video/clip_analyzer.dart';
import 'package:simple_shot_timer/services/video/clip_audio_source.dart';
import 'package:simple_shot_timer/services/video/clip_exporter.dart';
import 'package:simple_shot_timer/services/video/export_plan.dart';
import 'package:simple_shot_timer/services/video/hud.dart';
import 'package:simple_shot_timer/services/video/hud_painter.dart';
import 'package:simple_shot_timer/services/video/video_gallery.dart';
import 'package:simple_shot_timer/services/video/video_work_dir.dart';
import 'package:simple_shot_timer/utils/cancel_token.dart';

import 'clip_fixtures.dart';

class _FakeExporter implements ClipExporter {
  ExportRequest? request;
  CancelToken? cancel;
  var colorChecks = 0;
  bool needsFix = true;
  ExportException? error;

  /// Completes the export; null finishes at once.
  Completer<void>? running;

  /// A cancelled export goes on until this completes; null ends at once.
  Completer<void>? windingDown;

  @override
  Future<void> export(
    ExportRequest request, {
    void Function(double fraction)? onProgress,
    CancelToken? cancel,
  }) async {
    this.request = request;
    this.cancel = cancel;
    onProgress?.call(0.5);
    if (running != null) {
      await Future.any([running!.future, cancel!.whenCancelled]);
    }
    if (cancel?.isCancelled ?? false) {
      if (windingDown != null) await windingDown!.future;
      throw const ExportException(ExportError.cancelled);
    }
    if (error != null) throw error!;
    await File(request.output).writeAsString('mp4');
  }

  @override
  Future<bool> encoderNeedsColorFix() async {
    colorChecks++;
    return needsFix;
  }

  @override
  bool straightAlpha = false;

  /// What is free on the storage; null is a platform that doesn't say.
  int? free;

  @override
  Future<int?> freeBytes(String folder) async => free;
}

class _FakeGallery implements VideoGallery {
  bool allowed = true;
  bool broken = false;
  bool shareBroken = false;
  final saved = <String>[];
  final shared = <String>[];
  final shareOrigins = <Rect>[];

  /// Holds a save until completed.
  Completer<void>? saving;

  /// Runs as a save begins.
  void Function(String path)? onSave;

  @override
  Future<bool> save(String path) async {
    onSave?.call(path);
    if (saving != null) await saving!.future;
    if (broken) throw Exception('disk full');
    if (allowed) saved.add(path);
    return allowed;
  }

  @override
  Future<void> share(String path, {required Rect sharePositionOrigin}) async {
    if (shareBroken) throw Exception('no share sheet');
    shared.add(path);
    shareOrigins.add(sharePositionOrigin);
  }
}

/// Ends every export with [failure] at once.
class _FailingExport extends VideoExportController {
  _FailingExport(this.failure);

  final ExportFailed failure;

  @override
  ExportState build(int arg) => const ExportRunning(0);

  @override
  Future<void> start(ExportJob job) async => state = failure;
}

/// An export that is cancelled a second after it began.
class _CancelledExport extends VideoExportController {
  @override
  ExportState build(int arg) => const ExportRunning(0);

  @override
  Future<void> start(ExportJob job) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    state = const ExportCancelled();
  }
}

class _FakeEnvironment implements RunEnvironment {
  /// What the wake lock took, in order.
  final awake = <bool>[];

  /// Makes the wake lock refuse to come on.
  bool failAwakeOn = false;

  @override
  Future<void> setKeepAwake(bool on) async {
    if (on && failAwakeOn) throw StateError('wake lock');
    awake.add(on);
  }

  @override
  Future<void> setForeground(bool on) async {}
  @override
  Future<void> vibrate() async {}
}

void main() {
  late Directory temp;
  late VideoSession session;
  late _FakeExporter exporter;
  late _FakeGallery gallery;
  late _FakeEnvironment env;
  late ExportPlan? renderedPlan;
  Object? renderError;
  bool? renderedStraight;
  var renderedImages = 1;

  final analysis = analyzePcm(
    syntheticClip(extra: (x) => addBeep(x, 1.0, 300)),
    clipSampleRate,
  );
  final clip = AnalyzedClip(
    info: const ClipInfo(
      hasAudio: true,
      durationMs: 30000,
      videoMime: 'video/hevc',
      width: 3840,
      height: 2160,
      frameRate: 30,
    ),
    analysis: analysis,
    audioOriginMs: 0,
  );
  final string = HudString(
    TimerString(
      createdAt: DateTime(2026, 10, 23),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [Shot(index: 0, timeMs: 1500), Shot(index: 1, timeMs: 2000)],
      source: StringSource.video,
    ),
    startMs: 10000,
  );
  const labels = HudLabels(
    total: 'TOTAL',
    first: 'FIRST',
    average: 'AVERAGE',
    fastest: 'FASTEST',
    shots: 'SHOTS',
    penaltyTemplate: 'Penalty: \u0000s',
    locale: 'en',
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('export_test');
    session = VideoSession(temp);
    final picked = File('${temp.path}/clip.mp4')..writeAsStringSync('clip');
    await session.adopt(picked.path);
    exporter = _FakeExporter();
    gallery = _FakeGallery();
    env = _FakeEnvironment();
    renderedPlan = null;
    renderError = null;
    renderedImages = 1;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  /// [keepAwake] is the "Keep screen awake" setting. It is off unless a
  /// test is about it, so that `env.awake` lists what an export itself
  /// asks of the screen.
  Future<ProviderContainer> container({bool keepAwake = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      clipExporterProvider.overrideWithValue(exporter),
      videoGalleryProvider.overrideWithValue(gallery),
      runEnvironmentProvider.overrideWithValue(env),
      hudFrameRendererProvider.overrideWithValue((
          {required Directory dir,
          required ExportPlan plan,
          required HudString string,
          required HudOptions options,
          required HudLabels labels,
          ui.Image? logo,
          bool straightAlpha = false,
          void Function(double fraction)? onProgress,
          CancelToken? cancel}) async {
        renderedPlan = plan;
        renderedStraight = straightAlpha;
        await Directory('${dir.path}/clock').create(recursive: true);
        if (renderError != null) throw renderError!;
        for (var i = 1; i <= renderedImages; i++) {
          onProgress?.call(i / renderedImages);
        }
        return [
          OverlaySequence(
              dir: '${dir.path}/clock',
              width: 10,
              height: 10,
              timesUs: const [0],
              x: 0,
              y: 0),
        ];
      }),
    ]);
    addTearDown(c.dispose);
    await c
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(keepScreenAwake: keepAwake));
    return c;
  }

  /// The export [id], kept alive as the dialog keeps it.
  VideoExportController export(ProviderContainer c, int id) {
    c.listen(videoExportProvider(id), (_, __) {});
    return c.read(videoExportProvider(id).notifier);
  }

  const exportOrigin = Rect.fromLTWH(16, 720, 360, 52);
  const retryOrigin = Rect.fromLTWH(80, 495, 95, 44);

  test('video sharing sends the anchor rectangle to the native plugin',
      () async {
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? request;
    messenger.setMockMethodCallHandler(channel, (call) async {
      request = call;
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await const PluginVideoGallery()
        .share('/tmp/export.mp4', sharePositionOrigin: exportOrigin);

    expect(request?.method, 'shareFiles');
    expect(request?.arguments, containsPair('mimeTypes', ['video/mp4']));
    expect(request?.arguments, containsPair('originX', exportOrigin.left));
    expect(request?.arguments, containsPair('originY', exportOrigin.top));
    expect(request?.arguments, containsPair('originWidth', exportOrigin.width));
    expect(
        request?.arguments, containsPair('originHeight', exportOrigin.height));
  });

  ExportJob job(ExportTarget target, {Future<void>? playerReleased}) =>
      ExportJob(
        clip: clip,
        session: session,
        string: string,
        plan: ExportPlan(string, clip.info, fromMs: 0, toMs: 30000),
        options: const HudOptions(),
        labels: labels,
        target: target,
        sharePositionOrigin: exportOrigin,
        playerReleased: playerReleased,
      );

  test('initial video sharing forwards the export anchor', () async {
    final c = await container();
    await export(c, 1).start(job(ExportTarget.share));
    expect(gallery.shareOrigins, [exportOrigin]);
  });

  test('sharing after saving forwards the result dialog anchor', () async {
    final c = await container();
    final controller = export(c, 1);
    await controller.start(job(ExportTarget.photos));
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(gallery.shareOrigins, [retryOrigin]);
  });

  test('exports the string with margins, scaled, then saves it', () async {
    final c = await container();
    final seen = <ExportState>[];
    c.listen(videoExportProvider(1), (_, s) => seen.add(s),
        fireImmediately: true);
    await c
        .read(videoExportProvider(1).notifier)
        .start(job(ExportTarget.photos));

    final r = exporter.request!;
    expect((r.startMs, r.endMs), (7000, 16000));
    expect(r.shortSide, 1080);
    expect(r.colorFix, isTrue);
    expect(r.input, session.clipPath);
    expect(r.output, endsWith('SimpleShotTimer_2026-10-23_2.00s.mp4'));
    expect(renderedPlan!.frame.shortestSide, 1080);
    expect(
        seen.whereType<ExportRunning>().map((s) => (s.progress * 100).round()),
        // The clock runs for 2 of the 9 s: 2 in 11 for the overlay, then half
        // of the video.
        [0, 18, 59]);
    final done = seen.last as ExportDone;
    expect(done.saved, isTrue);
    expect(gallery.saved, [r.output]);
    expect(env.awake, [true, false]);
    // The overlay images are gone; the video stays for Share.
    expect(Directory('${session.dir.path}/overlay_1').existsSync(), isFalse);
    expect(File(r.output).existsSync(), isTrue);
  });

  test(
      'thousands of overlay images move the progress a percent at a time '
      '(#154)', () async {
    final c = await container();
    renderedImages = 5000;
    final seen = <ExportState>[];
    c.listen(videoExportProvider(1), (_, s) => seen.add(s),
        fireImmediately: true);
    await c
        .read(videoExportProvider(1).notifier)
        .start(job(ExportTarget.photos));
    final percents = [
      for (final s in seen.whereType<ExportRunning>())
        (s.progress * 100).floor()
    ];
    expect(percents, [for (var p = 0; p <= 18; p++) p, 59]);
  });

  test('the video is made only once the editor\'s player is gone', () async {
    final c = await container();
    final released = Completer<void>();
    final running = export(c, 1)
        .start(job(ExportTarget.photos, playerReleased: released.future));
    // The overlay doesn't wait for it.
    for (var i = 0; renderedPlan == null && i < 400; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(renderedPlan, isNotNull);
    expect(exporter.request, isNull);
    released.complete();
    await running;
    expect(exporter.request, isNotNull);
    expect(c.read(videoExportProvider(1)), isA<ExportDone>());
  });

  test('Cancel gets out of the wait for the editor\'s player', () async {
    final c = await container();
    final controller = export(c, 1);
    final running = controller.start(
        job(ExportTarget.photos, playerReleased: Completer<void>().future));
    for (var i = 0; renderedPlan == null && i < 400; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    controller.cancel();
    await running.timeout(const Duration(seconds: 5));
    expect(c.read(videoExportProvider(1)), isA<ExportCancelled>());
    expect(exporter.cancel?.isCancelled ?? true, isTrue);
    expect(gallery.saved, isEmpty);
    expect(Directory('${session.dir.path}/overlay_1').existsSync(), isFalse);
  });

  test('the overlay images are gone before the video is copied to Photos',
      () async {
    final c = await container();
    bool? there;
    gallery.onSave =
        (_) => there = Directory('${session.dir.path}/overlay_1').existsSync();
    await export(c, 1).start(job(ExportTarget.photos));
    expect(there, isFalse);
  });

  test('a new export deletes the video of the one before', () async {
    final c = await container();
    await export(c, 1).start(job(ExportTarget.photos));
    final first = exporter.request!.output;
    expect(File(first).existsSync(), isTrue);
    await export(c, 2).start(job(ExportTarget.photos));
    expect(File(first).existsSync(), isFalse);
    expect(File(exporter.request!.output).existsSync(), isTrue);
    expect(File(session.clipPath).existsSync(), isTrue);
  });

  test('says at once that the storage is too full, and starts when it isn\'t',
      () async {
    final c = await container();
    final least = job(ExportTarget.photos).plan.leastBytes(string);
    exporter.free = least - 1;
    await export(c, 1).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)),
        isA<ExportFailed>().having((s) => s.noSpace, 'noSpace', isTrue));
    expect(renderedPlan, isNull);
    expect(exporter.request, isNull);
    expect(env.awake, [true, false]);

    exporter.free = least;
    await export(c, 2).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(2)), isA<ExportDone>());
  });

  test('asks the encoder about its colours once, then remembers', () async {
    final c = await container();
    exporter.needsFix = false;
    await export(c, 1).start(job(ExportTarget.share));
    await export(c, 2).start(job(ExportTarget.share));
    expect(exporter.colorChecks, 1);
    expect(exporter.request!.colorFix, isFalse);
    expect(gallery.shared, hasLength(2));
  });

  test('Cancel stops the export and lets the screen sleep', () async {
    final c = await container();
    exporter.running = Completer();
    final controller = export(c, 1);
    final running = controller.start(job(ExportTarget.photos));
    await pumpEventQueue();
    controller.cancel();
    await running;
    expect(exporter.cancel!.isCancelled, isTrue);
    expect(c.read(videoExportProvider(1)), isA<ExportCancelled>());
    expect(gallery.saved, isEmpty);
    expect(env.awake, [true, false]);
    expect(Directory('${session.dir.path}/overlay_1').existsSync(), isFalse);
  });

  test(
      'an export counts as at work until its video is saved, and no longer '
      '(#92: a shared drill waits for it)', () async {
    final c = await container();
    final atWork = c.read(exportActivityProvider).running;
    expect(atWork.value, isFalse);

    exporter.running = Completer();
    final first = export(c, 1);
    final running = first.start(job(ExportTarget.photos));
    await pumpEventQueue();
    expect(atWork.value, isTrue);
    exporter.running!.complete();
    await running;
    expect(c.read(videoExportProvider(1)), isA<ExportDone>());
    expect(atWork.value, isFalse);

    // Cancelled, it is over at once, whatever is still winding down.
    exporter.running = Completer();
    exporter.windingDown = Completer();
    final second = export(c, 2);
    final cancelled = second.start(job(ExportTarget.photos));
    await pumpEventQueue();
    expect(atWork.value, isTrue);
    second.cancel();
    expect(atWork.value, isFalse);
    exporter.windingDown!.complete();
    await cancelled;
    expect(atWork.value, isFalse);

    // One that fails is over too.
    renderError = StateError('no memory');
    await export(c, 3).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(3)), isA<ExportFailed>());
    expect(atWork.value, isFalse);
  });

  test(
      'Cancel lets the screen sleep at once, not when the export has wound '
      'down', () async {
    final c = await container();
    exporter.running = Completer();
    exporter.windingDown = Completer();
    final controller = export(c, 1);
    final running = controller.start(job(ExportTarget.photos));
    await pumpEventQueue();
    controller.cancel();
    await pumpEventQueue();
    expect(env.awake, [true, false]);

    exporter.windingDown!.complete();
    await running;
    expect(env.awake, [true, false], reason: 'released once');
  });

  test('an export closed while it runs lets the screen sleep at once',
      () async {
    final c = await container();
    exporter.running = Completer();
    exporter.windingDown = Completer();
    // The dialog is what keeps the export alive.
    final dialog = c.listen(videoExportProvider(1), (_, __) {});
    final running =
        c.read(videoExportProvider(1).notifier).start(job(ExportTarget.photos));
    // The overlay is drawn with real file I/O first: wait for the exporter.
    for (var i = 0; exporter.cancel == null && i < 400; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(env.awake, [true]);

    dialog.close();
    await pumpEventQueue();
    expect(exporter.cancel!.isCancelled, isTrue);
    expect(env.awake, [true, false]);

    exporter.windingDown!.complete();
    await running;
    expect(env.awake, [true, false]);
  });

  test('once the video goes to Photos, Cancel no longer cancels', () async {
    final c = await container();
    gallery.saving = Completer();
    final controller = export(c, 1);
    final running = controller.start(job(ExportTarget.photos));
    for (var i = 0;
        c.read(videoExportProvider(1)) is! ExportSaving && i < 200;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.read(videoExportProvider(1)), isA<ExportSaving>());
    controller.cancel();
    gallery.saving!.complete();
    await running;
    expect(c.read(videoExportProvider(1)),
        isA<ExportDone>().having((s) => s.saved, 'saved', isTrue));
    expect(gallery.saved, hasLength(1));
  });

  test('sharing after a save keeps it saved', () async {
    final c = await container();
    final controller = export(c, 1);
    await controller.start(job(ExportTarget.photos));
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(gallery.shared, [exporter.request!.output]);
    expect(c.read(videoExportProvider(1)),
        isA<ExportDone>().having((s) => s.saved, 'saved', isTrue));
  });

  test('a share that fails says so, and Share again can still work', () async {
    final c = await container();
    gallery.shareBroken = true;
    final controller = export(c, 1);
    await controller.start(job(ExportTarget.photos));
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(
        c.read(videoExportProvider(1)),
        isA<ExportDone>()
            .having((s) => s.shareFailed, 'shareFailed', isTrue)
            .having((s) => s.saved, 'saved', isTrue));
    gallery.shareBroken = false;
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(gallery.shared, [exporter.request!.output]);
    expect(c.read(videoExportProvider(1)),
        isA<ExportDone>().having((s) => s.shareFailed, 'shareFailed', isFalse));
  });

  test('the overlay images come in the alpha the exporter takes', () async {
    final c = await container();
    for (final straight in [true, false]) {
      exporter.straightAlpha = straight;
      await export(c, straight ? 1 : 2).start(job(ExportTarget.photos));
      expect(renderedStraight, straight);
    }
  });

  test('a full storage says so', () async {
    final c = await container();
    exporter.error = const ExportException(ExportError.noSpace, 'ENOSPC');
    await export(c, 1).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)),
        isA<ExportFailed>().having((s) => s.noSpace, 'noSpace', isTrue));
  });

  test('an error drawing the overlay ends the export and lets it sleep',
      () async {
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);
    final c = await container();
    renderError = StateError('a bug');
    await export(c, 1).start(job(ExportTarget.photos));
    expect(
        c.read(videoExportProvider(1)),
        isA<ExportFailed>()
            .having((s) => s.noSpace, 'noSpace', isFalse)
            .having((s) => s.detail, 'detail', 'Bad state: a bug'));
    expect(env.awake, [true, false]);
    expect(reported.single.exception, isA<StateError>());
  });

  test('the video never replaces a clip of the same name', () async {
    // An earlier export picked again on the same day, same total.
    final name = ExportPlan.fileName(string.date, string.string.totalTimeMs);
    session = VideoSession(Directory('${temp.path}/again')..createSync());
    final picked = File('${temp.path}/$name')..writeAsStringSync('clip');
    await session.adopt(picked.path);
    final c = await container();
    await export(c, 1).start(job(ExportTarget.photos));
    final r = exporter.request!;
    expect(r.output, isNot(r.input));
    expect(File(r.input).readAsStringSync(), 'clip');
    expect(File(r.output).readAsStringSync(), 'mp4');
  });

  test('a refused save still leaves the video to share', () async {
    final c = await container();
    gallery.allowed = false;
    final controller = export(c, 1);
    await controller.start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)),
        isA<ExportNotSaved>().having((s) => s.denied, 'denied', isTrue));
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(gallery.shared, [exporter.request!.output]);
  });

  test('a save that fails says so and still leaves the video to share',
      () async {
    final c = await container();
    gallery.broken = true;
    final controller = export(c, 1);
    await controller.start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)),
        isA<ExportNotSaved>().having((s) => s.denied, 'denied', isFalse));
    await controller.deliver(ExportTarget.share,
        sharePositionOrigin: retryOrigin);
    expect(gallery.shared, [exporter.request!.output]);
    expect(c.read(videoExportProvider(1)), isA<ExportDone>());
  });

  test('a cancelled export tidying up never lets a new one sleep', () async {
    final c = await container();
    exporter.running = Completer();
    final first = export(c, 1);
    final firstRun = first.start(job(ExportTarget.photos));
    await pumpEventQueue();
    first.cancel();
    exporter.running = Completer();
    final secondRun = export(c, 2).start(job(ExportTarget.photos));
    await firstRun;
    await pumpEventQueue();
    // The second export asked before the first one's release had its turn,
    // so the screen was never switched off in between.
    expect(env.awake, [true, true]);
    exporter.running!.complete();
    await secondRun;
    expect(env.awake, [true, true, false]);
    expect(c.read(videoExportProvider(2)), isA<ExportDone>());
  });

  test('an export the platform can\'t run names the reason', () async {
    final c = await container();
    exporter.error = const ExportException(ExportError.unavailable);
    await export(c, 1).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)),
        isA<ExportFailed>().having((s) => s.detail, 'detail', 'unavailable'));
  });

  test('a failed export says why and cleans up', () async {
    final c = await container();
    exporter.error = const ExportException(
        ExportError.failed, 'AVFoundationErrorDomain -11800');
    await export(c, 1).start(job(ExportTarget.photos));
    expect(
        c.read(videoExportProvider(1)),
        isA<ExportFailed>().having(
            (s) => s.detail, 'detail', 'AVFoundationErrorDomain -11800'));
    expect(env.awake, [true, false]);
    expect(Directory('${session.dir.path}/overlay_1').existsSync(), isFalse);
  });

  test('a screen that will not stay on does not stop the export', () async {
    final c = await container();
    env.failAwakeOn = true;
    await export(c, 1).start(job(ExportTarget.photos));
    expect(c.read(videoExportProvider(1)), isA<ExportDone>());
    expect(gallery.saved, hasLength(1));
    expect(env.awake, isNot(contains(true)));
  });

  group('with "Keep screen awake" on', () {
    test('an export that finishes leaves the screen on', () async {
      final c = await container(keepAwake: true);
      await export(c, 1).start(job(ExportTarget.photos));
      expect(c.read(videoExportProvider(1)), isA<ExportDone>());
      expect(env.awake, isNotEmpty);
      expect(env.awake, everyElement(isTrue));
    });

    test('a cancelled export leaves the screen on', () async {
      final c = await container(keepAwake: true);
      exporter.running = Completer();
      final controller = export(c, 1);
      final running = controller.start(job(ExportTarget.photos));
      await pumpEventQueue();
      controller.cancel();
      await running;
      expect(c.read(videoExportProvider(1)), isA<ExportCancelled>());
      expect(env.awake, isNotEmpty);
      expect(env.awake, everyElement(isTrue));
    });

    test(
        'switched off during an export, it lets the screen go when the '
        'export is done', () async {
      final c = await container(keepAwake: true);
      exporter.running = Completer();
      final running = export(c, 1).start(job(ExportTarget.photos));
      await pumpEventQueue();
      await c
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(keepScreenAwake: false));
      await pumpEventQueue();
      expect(env.awake, everyElement(isTrue), reason: 'the export holds it');

      exporter.running!.complete();
      await running;
      expect(env.awake.last, isFalse);
    });
  });

  group('the plan', () {
    test('keeps 4K under 1080, 60 fps sources at 60 and names the file', () {
      final plan = ExportPlan(string, clip.info, fromMs: 0, toMs: 30000);
      expect(plan.frame, const ui.Size(1920, 1080));
      expect(plan.maxFps, isNull);
      final fast = ExportPlan(
        string,
        const ClipInfo(
            hasAudio: true,
            durationMs: 30000,
            width: 1080,
            height: 1920,
            frameRate: 120),
        fromMs: 0,
        toMs: 30000,
      );
      expect(fast.shortSide, isNull);
      expect((fast.fps, fast.maxFps), (60.0, 60.0));
      expect(fast.bitrate, 16000000);
      expect(ExportPlan.fileName(DateTime(2026, 1, 2), 21470),
          'SimpleShotTimer_2026-01-02_21.47s.mp4');
    });

    test('the overlay\'s part of the time is that of the running clock', () {
      final around = ExportPlan(string, clip.info, fromMs: 0, toMs: 30000);
      expect(around.overlayShare(string), closeTo(2 / 11, 1e-9));
      // Next to nothing of a long video.
      expect(ExportPlan.whole(clip.info).overlayShare(string),
          closeTo(2 / 32, 1e-9));
      // A single shot on START: no clock to draw.
      final still = HudString(
          string.string.copyWith(shots: [Shot(index: 0, timeMs: 0)]),
          startMs: 10000);
      expect(around.overlayShare(still), 0);
    });

    test('the least storage never asks for more than exports were seen to take',
        () {
      // Three minutes at 1080 x 1920 and 50 fps on the S21 FE (#154): the
      // clock ran 168.62 s; 467 MB of overlay images, a 357 MB video.
      const info = ClipInfo(
          hasAudio: true,
          durationMs: 178000,
          width: 1080,
          height: 1920,
          frameRate: 50);
      final long = HudString(
          string.string.copyWith(shots: [Shot(index: 0, timeMs: 168620)]),
          startMs: 1450);
      final plan = ExportPlan(long, info, fromMs: 0, toMs: 178000);
      expect(plan.leastBytes(long), inInclusiveRange(500e6, 467e6 + 357e6));
      // Without much of a clock: the video and its copy in Photos.
      final hour = ExportPlan.whole(const ClipInfo(
          hasAudio: true,
          durationMs: 3600000,
          width: 1920,
          height: 1080,
          frameRate: 60));
      expect(
          hour.leastBytes(string), closeTo(2 * hour.bitrate / 2 / 8 * 3600, 1));
    });

    test('stays inside the analysed part', () {
      final plan = ExportPlan(string, clip.info, fromMs: 9000, toMs: 13000);
      expect((plan.startMs, plan.endMs), (9000, 13000));
    });

    test('the whole video: first frame to last, sized the same', () {
      final around = ExportPlan(string, clip.info, fromMs: 0, toMs: 30000);
      final whole = ExportPlan.whole(clip.info);
      expect((around.startMs, around.endMs), (7000, 16000));
      expect((whole.startMs, whole.endMs), (0, 30000));
      expect((whole.frame, whole.shortSide, whole.fps, whole.bitrate),
          (around.frame, around.shortSide, around.fps, around.bitrate));
    });
  });

  group('the dialog', () {
    setUp(rootBundle.clear);

    /// Opens the dialog over an export that [export] stands in for.
    Future<void> open(
      WidgetTester tester,
      VideoExportController Function() export,
    ) async {
      final c = ProviderContainer(overrides: [
        videoExportProvider.overrideWith(export),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showExportDialog(context, job(ExportTarget.photos)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      // AppLocalizations reads its JSON from the asset bundle: real I/O.
      for (var i = 0; find.text('open').evaluate().isEmpty && i < 200; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> showFailure(WidgetTester tester, ExportFailed failure) async {
      await open(tester, () => _FailingExport(failure));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'cancelled with a preview open above it, the dialog closes itself '
        'and the preview stays', (tester) async {
      await open(tester, _CancelledExport.new);
      expect(find.byType(AlertDialog), findsOneWidget);
      // A shared drill that waited for the export shows its preview the
      // moment the export is over: above this dialog (issue #92).
      showModalBottomSheet<void>(
        context: tester.element(find.byType(AlertDialog)),
        builder: (_) => const Text('preview'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('preview'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('preview'), findsOneWidget);
    });

    testWidgets('a failure shows its detail, and Copy copies it',
        (tester) async {
      final copied = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map<Object?, Object?>)['text']);
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      const detail =
          'AVFoundationErrorDomain -11800 / NSOSStatusErrorDomain -12902';
      await showFailure(tester, const ExportFailed(detail: detail));

      expect(find.text('The video couldn’t be exported.'), findsOneWidget);
      expect(find.text(detail), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copied, [detail]);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('a full storage says what to do, with nothing to copy',
        (tester) async {
      await showFailure(
          tester, const ExportFailed(noSpace: true, detail: 'ENOSPC'));
      expect(find.textContaining('free space'), findsOneWidget);
      expect(find.text('ENOSPC'), findsNothing);
      expect(find.text('Copy'), findsNothing);
    });
  });
}
