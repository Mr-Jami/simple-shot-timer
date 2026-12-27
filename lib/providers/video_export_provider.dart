// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../services/screen_wake.dart';
import '../services/video/analyzed_clip.dart';
import '../services/video/clip_exporter.dart';
import '../services/video/export_plan.dart';
import '../services/video/hud.dart';
import '../services/video/hud_painter.dart';
import '../services/video/video_work_dir.dart';
import '../utils/cancel_token.dart';
import '../utils/failures.dart';
import 'app_busy_provider.dart';
import 'providers.dart';
import 'screen_wake_provider.dart';
import 'video_providers.dart';

/// Where the exported video goes once it's made.
enum ExportTarget { photos, share }

/// Everything an export needs from the editor.
class ExportJob {
  const ExportJob({
    required this.clip,
    required this.session,
    required this.string,
    required this.plan,
    required this.options,
    required this.labels,
    required this.target,
    required this.sharePositionOrigin,
    this.logo,
    this.playerReleased,
  });

  final AnalyzedClip clip;

  /// The clip's work folder: the export is made there and goes with it.
  final VideoSession session;
  final HudString string;
  final ExportPlan plan;
  final HudOptions options;
  final HudLabels labels;
  final ExportTarget target;
  final ui.Rect sharePositionOrigin;
  final ui.Image? logo;

  /// Done once the editor has let go of its video player: only then is the
  /// video made, so that a phone never holds decoders for both. Never fails.
  final Future<void>? playerReleased;
}

sealed class ExportState {
  const ExportState();
}

class ExportRunning extends ExportState {
  const ExportRunning(this.progress, {this.remaining});

  /// 0..1 over the overlay and the video.
  final double progress;

  /// Known once enough has been done to tell.
  final Duration? remaining;
}

/// The video is made and going to Photos: past the point of cancelling.
class ExportSaving extends ExportState {
  const ExportSaving();
}

class ExportDone extends ExportState {
  const ExportDone(this.path, {this.saved = false, this.shareFailed = false});

  final String path;

  /// In the phone's videos (a later Share keeps it so).
  final bool saved;

  /// The share sheet didn't open; Share again may.
  final bool shareFailed;
}

/// The video is made but couldn't go to the phone's videos: not allowed
/// ([denied]), or the save failed. It can still be shared.
class ExportNotSaved extends ExportState {
  const ExportNotSaved(this.path, {required this.denied});

  final String path;
  final bool denied;
}

class ExportFailed extends ExportState {
  const ExportFailed({this.noSpace = false, this.detail});

  /// The phone's storage ran full.
  final bool noSpace;

  /// What went wrong, untranslated, to copy into a bug report: the
  /// platform's message (an error code on iOS), or the Dart error.
  final String? detail;
}

class ExportCancelled extends ExportState {
  const ExportCancelled();
}

/// One export: the overlay images, then the video, then Save or Share.
/// Keeps the screen on meanwhile. One controller per export (the family
/// argument), like the import.
///
/// At its fullest it holds the overlay images and the video, then the video
/// and its copy; and the editor's work folder keeps one exported video at
/// most, the last.
class VideoExportController
    extends AutoDisposeFamilyNotifier<ExportState, int> {
  final _cancel = CancelToken();
  final _clock = Stopwatch();
  late final ScreenWake _wake;
  late final ExportActivity _activity;
  var _disposed = false;

  @override
  ExportState build(int arg) {
    _wake = ref.read(screenWakeProvider);
    _activity = ref.read(exportActivityProvider);
    ref.onDispose(() {
      _disposed = true;
      _cancel.cancel();
      unawaited(_wake.release(this));
      _activity.ended(this);
    });
    return const ExportRunning(0);
  }

  Future<void> start(ExportJob job) async {
    // Its own folders: a cancelled export still tidying up can't touch them,
    // and the video can't replace the clip, which may carry the same name
    // (an earlier export picked again).
    final overlayDir = Directory(p.join(job.session.dir.path, 'overlay_$arg'));
    final exportDir = job.session.exportDir(arg);
    final overlayShare = job.plan.overlayShare(job.string);
    _clock.start();
    // Until Save or Share is through: a shared drill that arrives meanwhile
    // waits (issue #92).
    _activity.began(this);
    try {
      // Whatever "Keep screen awake" says. The hold is this export's own
      // and is let go on every way out (at once on cancel), so it never
      // takes the screen from a newer export, a run or the setting.
      await _wake.hold(this);
      // Their dialogs, with Share, are closed.
      await job.session.deleteExports();
      final exporter = ref.read(clipExporterProvider);
      final free = await exporter.freeBytes(job.session.dir.path);
      if (free != null && free < job.plan.leastBytes(job.string)) {
        throw const ExportException(ExportError.noSpace);
      }
      final colorFix = await _colorFix();
      final overlays = await ref.read(hudFrameRendererProvider)(
        dir: overlayDir,
        plan: job.plan,
        string: job.string,
        options: job.options,
        labels: job.labels,
        logo: job.logo,
        straightAlpha: exporter.straightAlpha,
        onProgress: (f) => _progress(overlayShare * f),
        cancel: _cancel,
      );
      await exportDir.create(recursive: true);
      final output = p.join(
        exportDir.path,
        ExportPlan.fileName(job.string.date, job.string.string.totalTimeMs),
      );
      if (job.playerReleased case final released?) {
        await Future.any([released, _cancel.whenCancelled]);
      }
      await exporter.export(
        ExportRequest.fromPlan(
          job.plan,
          input: job.session.clipPath,
          output: output,
          overlays: overlays,
          colorFix: colorFix,
        ),
        onProgress: (f) => _progress(overlayShare + (1 - overlayShare) * f),
        cancel: _cancel,
      );
      // Before the copy, which needs their room.
      await _delete(overlayDir);
      if (!_cancel.isCancelled) {
        await _deliver(output, job.target, job.sharePositionOrigin);
      }
    } catch (e, stack) {
      // Errors too: the dialog never stays on Exporting for good.
      if (_cancel.isCancelled ||
          (e is ExportException && e.error == ExportError.cancelled)) {
        _emit(const ExportCancelled());
      } else {
        if (e is! Exception) {
          FlutterError.reportError(FlutterErrorDetails(
            exception: e,
            stack: stack,
            library: 'video export',
          ));
        }
        _emit(ExportFailed(
          noSpace: (e is ExportException && e.error == ExportError.noSpace) ||
              isStorageFull(e),
          detail: switch (e) {
            ExportException(:final error, :final message) =>
              message ?? error.name,
            _ => '$e',
          },
        ));
      }
    } finally {
      _activity.ended(this);
      await _wake.release(this);
      await _delete(overlayDir);
    }
  }

  /// Deletes [dir] if it's there. Whatever stays goes with the editor.
  Future<void> _delete(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // In use, or already gone.
    }
  }

  /// Saves or shares the exported video again (the result's buttons).
  Future<void> deliver(ExportTarget target,
      {required ui.Rect sharePositionOrigin}) async {
    final path = switch (state) {
      ExportDone(:final path) || ExportNotSaved(:final path) => path,
      _ => null,
    };
    if (path != null) await _deliver(path, target, sharePositionOrigin);
  }

  /// Stops the export; what it made so far is deleted.
  void cancel() {
    if (state is! ExportRunning) return;
    _cancel.cancel();
    unawaited(_wake.release(this));
    _activity.ended(this);
    _emit(const ExportCancelled());
  }

  /// Saves or shares [path]. A save that fails leaves the video to share.
  Future<void> _deliver(
      String path, ExportTarget target, ui.Rect sharePositionOrigin) async {
    final gallery = ref.read(videoGalleryProvider);
    final saved = switch (state) {
      ExportDone(:final saved) => saved,
      _ => false,
    };
    try {
      switch (target) {
        case ExportTarget.photos:
          _emit(const ExportSaving());
          _emit(await gallery.save(path)
              ? ExportDone(path, saved: true)
              : ExportNotSaved(path, denied: true));
        case ExportTarget.share:
          await gallery.share(path, sharePositionOrigin: sharePositionOrigin);
          _emit(ExportDone(path, saved: saved));
      }
    } on Exception {
      _emit(target == ExportTarget.photos
          ? ExportNotSaved(path, denied: false)
          : ExportDone(path, saved: saved, shareFailed: true));
    }
  }

  /// Whether to correct the encoder's colours: asked once, then kept.
  Future<bool> _colorFix() async {
    final settings = ref.read(settingsServiceProvider);
    final known = settings.encoderColorFix;
    if (known != null) return known;
    try {
      final fix = await ref.read(clipExporterProvider).encoderNeedsColorFix();
      await settings.setEncoderColorFix(fix);
      return fix;
    } on ExportException {
      // No answer: export as the encoder makes it.
      return false;
    }
  }

  /// Tells the dialog about each whole percent, which is what it shows: an
  /// overlay image is done every few milliseconds, and a frame of the page
  /// for each would hold up the next ones (issue #154).
  void _progress(double progress) {
    final running = state;
    if (_cancel.isCancelled || running is! ExportRunning) return;
    if ((progress * 100).floor() == (running.progress * 100).floor()) return;
    final elapsed = _clock.elapsed;
    // Guessed from the pace so far, once there is enough of it.
    final remaining = progress > 0.05 && elapsed > const Duration(seconds: 2)
        ? elapsed * ((1 - progress) / progress)
        : null;
    _emit(ExportRunning(progress, remaining: remaining));
  }

  /// The dialog may have closed (and this controller with it) while work
  /// was still finishing.
  void _emit(ExportState next) {
    if (!_disposed) state = next;
  }
}

final videoExportProvider = NotifierProvider.autoDispose
    .family<VideoExportController, ExportState, int>(
  VideoExportController.new,
);
