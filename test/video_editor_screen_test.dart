// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/clip_editor_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/video_export_provider.dart';
import 'package:simple_shot_timer/providers/video_providers.dart';
import 'package:simple_shot_timer/screens/video_editor_screen.dart';
import 'package:simple_shot_timer/screens/video_export_options.dart';
import 'package:simple_shot_timer/services/timer_ports.dart';
import 'package:simple_shot_timer/services/video/analyzed_clip.dart';
import 'package:simple_shot_timer/services/video/clip_analyzer.dart';
import 'package:simple_shot_timer/services/video/clip_analyzer_runner.dart';
import 'package:simple_shot_timer/services/video/clip_audio_source.dart';
import 'package:simple_shot_timer/services/video/clip_exporter.dart';
import 'package:simple_shot_timer/services/video/export_plan.dart';
import 'package:simple_shot_timer/services/video/hud.dart';
import 'package:simple_shot_timer/services/video/hud_painter.dart';
import 'package:simple_shot_timer/services/video/video_string_store.dart';
import 'package:simple_shot_timer/services/video/video_work_dir.dart';
import 'package:simple_shot_timer/utils/cancel_token.dart';
import 'package:simple_shot_timer/widgets/editor/editor_transport.dart';
import 'package:simple_shot_timer/widgets/editor/marker_panel.dart';
import 'package:simple_shot_timer/widgets/editor/sensitivity_selector.dart';
import 'package:simple_shot_timer/widgets/string_summary_grid.dart';
import 'package:simple_shot_timer/widgets/timeline/shot_timeline.dart';
import 'package:simple_shot_timer/widgets/timeline/timeline_controller.dart';
import 'package:simple_shot_timer/widgets/video/clear_area_hint.dart';
import 'package:simple_shot_timer/widgets/video/hud_overlay.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'clip_fixtures.dart';
import 'roboto.dart';

class _MemoryStore implements VideoStringStore {
  final saved = <TimerString>[];

  /// Fails the next write, as a full disk would.
  var failNext = false;

  /// While set, a write is done only once it completes.
  Completer<void>? slow;

  @override
  Future<TimerString> insertString(TimerString s,
      {required int historyCap}) async {
    await slow?.future;
    if (failNext) {
      failNext = false;
      throw Exception('disk full');
    }
    saved.add(s);
    return s.copyWith(id: saved.length);
  }

  @override
  Future<void> updateVideoString(TimerString s) async => saved.add(s);

  /// The ids of the strings deleted.
  final deleted = <int>[];

  /// Fails every delete while set.
  var failDelete = false;

  @override
  Future<void> deleteString(int id) async {
    if (failDelete) throw Exception('database locked');
    deleted.add(id);
  }
}

/// No video platform in tests: the player fails to start and the editor
/// carries on over a black picture, as with a clip the phone can't play.
class _Session extends VideoSession {
  _Session() : super(Directory('session'));

  @override
  String get clipPath => 'clip.mp4';

  @override
  Future<void> deleteExports() async {}

  @override
  Future<void> dispose() async {}
}

/// A video platform whose clips start and play: each position report (every
/// 100 ms while playing) is 100 ms on from the last.
class _PlayingVideo extends VideoPlayerPlatform {
  final _events = <int, StreamController<VideoEvent>>{};
  var _position = Duration.zero;

  /// The players there are: each has a decoder on a phone.
  final alive = <int>{};

  /// What the player was asked for, in order: a seek's ms, or 'play'.
  final asked = <Object>[];

  /// While set, seeks land only once it completes, as on a slow decoder.
  Completer<void>? slowSeek;

  /// While set, a player opens only once it completes.
  Completer<void>? slowOpen;

  /// No clip opens, as with one the phone can't play.
  var failOpen = false;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    await slowOpen?.future;
    if (failOpen) throw PlatformException(code: 'unplayable');
    final id = _events.length;
    alive.add(id);
    _events[id] = StreamController<VideoEvent>()
      ..add(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 7),
        size: const Size(1920, 1080),
      ));
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    alive.remove(playerId);
    await _events[playerId]!.close();
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> play(int playerId) async => asked.add('play');

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    asked.add(position.inMilliseconds);
    await slowSeek?.future;
    _position = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async =>
      _position += const Duration(milliseconds: 100);

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

/// Export just far enough to reach the overlay images.
class _Awake implements RunEnvironment {
  @override
  Future<void> setKeepAwake(bool on) async {}
  @override
  Future<void> setForeground(bool on) async {}
  @override
  Future<void> vibrate() async {}
}

/// A detection that takes until [findOneMore].
class _SlowAnalyzer implements ClipAnalyzerRunner {
  final _found = Completer<ClipAnalysis>();

  /// It finds the shots of the test clip and another at 5 s.
  void findOneMore() => _found.complete(analyzePcm(
        syntheticClip(extra: (x) {
          addBeep(x, 1.0, 300);
          addShot(x, 5, referenceNoise());
        }),
        clipSampleRate,
      ));

  @override
  Future<ClipAnalysis> resense(
          ClipAnalysis analysis, ShotSensitivity sensitivity) =>
      _found.future;

  @override
  Future<ClipAnalysis> analyze(String pcmPath, int sampleRate) =>
      throw UnimplementedError();
}

class _NoExporter implements ClipExporter {
  @override
  Future<void> export(
    ExportRequest request, {
    void Function(double fraction)? onProgress,
    CancelToken? cancel,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> encoderNeedsColorFix() async => false;

  @override
  Future<int?> freeBytes(String folder) async => null;

  @override
  bool get straightAlpha => false;
}

/// An export at work until it is cancelled.
class _HeldExport extends VideoExportController {
  static ExportJob? job;

  @override
  ExportState build(int arg) => const ExportRunning(0);

  @override
  Future<void> start(ExportJob job) async => _HeldExport.job = job;

  @override
  void cancel() => state = const ExportCancelled();
}

/// Makes stills of a clip: [jpeg], once [ready].
class _Stills extends Fake implements ClipAudioSource {
  _Stills(this.jpeg);

  final Uint8List? jpeg;
  final ready = Completer<void>();
  final asked = <int>[];

  @override
  Future<void> thumbnails(
    String path, {
    required List<int> timesMs,
    int width = 160,
    bool exact = false,
    required void Function(int index, Uint8List jpeg) onFrame,
    CancelToken? cancel,
  }) async {
    expect(exact, isTrue);
    asked.addAll(timesMs);
    await ready.future;
    if (jpeg != null) onFrame(0, jpeg!);
  }
}

void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs overflow the
  // marker panel on a 360 dp screen.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _MemoryStore store;

  final analysis = analyzePcm(
    syntheticClip(extra: (x) => addBeep(x, 1.0, 300)),
    clipSampleRate,
  );

  /// The editor over a page standing in for the Video tab, on the 7 s clip
  /// unless [seconds] asks for a longer one, or one without a [beep]. The
  /// clip's size is unknown unless [frame] gives it. With [saved] it is that
  /// string, reopened.
  Future<ClipEditorState Function()> openEditor(
    WidgetTester tester, {
    int seconds = 7,
    bool beep = true,
    String language = 'en',
    Size? frame,
    TimerString? saved,
    List<Override> overrides = const [],
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 1400 * 3);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    store = _MemoryStore();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      videoStringStoreProvider.overrideWithValue(store),
      ...overrides,
    ]);
    addTearDown(container.dispose);
    final args = ClipEditorArgs(
      clip: AnalyzedClip(
        info: ClipInfo(
          hasAudio: true,
          durationMs: seconds * 1000,
          videoMime: 'video/avc',
          width: frame?.width.round(),
          height: frame?.height.round(),
        ),
        analysis: seconds == 7 && beep
            ? analysis
            : analyzePcm(
                syntheticClip(
                  seconds: seconds.toDouble(),
                  extra: beep ? (x) => addBeep(x, 1.0, 300) : null,
                ),
                clipSampleRate,
              ),
        audioOriginMs: 0,
      ),
      session: _Session(),
      importedAt: DateTime(2026, 10, 23, 14),
      saved: saved,
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(language),
        supportedLocales: [
          for (final l in kSupportedAppLocales) Locale(l.code)
        ],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => VideoEditorScreen(args: args),
              )),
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
    await tester.pumpAndSettle();
    return () => container.read(clipEditorProvider(args));
  }

  /// Taps the string's shot number [ordinal] on the timeline, half a second
  /// from the playhead, which then glides to it.
  Future<void> tapShot(WidgetTester tester, int ordinal) async {
    final timeline = tester.widget<ShotTimeline>(find.byType(ShotTimeline));
    final shot = timeline.markers.singleWhere((m) => m.ordinal == ordinal);
    timeline.controller.centreOn(shot.ms - 500, animate: false);
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(ShotTimeline)) +
        Offset(timeline.controller.pxPerSecond / 2, 0));
  }

  Future<void> selectFirstShot(WidgetTester tester) async {
    await tapShot(tester, 1);
    await tester.pumpAndSettle();
  }

  Future<void> deleteFirstShot(WidgetTester tester) async {
    await selectFirstShot(tester);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  final undoBar = find.text('Shot deleted');

  testWidgets('the Undo of a deleted shot goes with the editor',
      (tester) async {
    await openEditor(tester);
    await deleteFirstShot(tester);
    expect(undoBar, findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(undoBar, findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the Undo bar times out, and goes once another edit is made',
      (tester) async {
    await openEditor(tester);
    await deleteFirstShot(tester);
    expect(undoBar, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(undoBar, findsNothing);

    // Undo would now revert the nudge, not the delete it names.
    await deleteFirstShot(tester);
    await selectFirstShot(tester);
    expect(undoBar, findsOneWidget);
    await tester.tap(find.byTooltip('1 ms later'));
    await tester.pumpAndSettle();
    expect(undoBar, findsNothing);
  });

  testWidgets('with a screen reader the Undo bar stays, and Undo restores',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final state = await openEditor(tester);
    final shots = state().doc.activeShots.length;
    await deleteFirstShot(tester);
    expect(state().doc.activeShots, hasLength(shots - 1));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(undoBar, findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(state().doc.activeShots, hasLength(shots));
    expect(undoBar, findsNothing);
  });

  /// Exports up to the overlay images, handing their plan to [onPlan] and
  /// the overlay's choices to [onOptions].
  List<Override> exportToOverlay(
    void Function(ExportPlan plan) onPlan, {
    void Function(HudOptions options)? onOptions,
  }) =>
      [
        runEnvironmentProvider.overrideWithValue(_Awake()),
        clipExporterProvider.overrideWithValue(_NoExporter()),
        clipAudioSourceProvider
            .overrideWithValue(_Stills(null)..ready.complete()),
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
          onPlan(plan);
          onOptions?.call(options);
          throw const ExportException(ExportError.cancelled);
        }),
      ];

  testWidgets('Whole video exports the clip from its first frame to its last',
      (tester) async {
    ExportPlan? exported;
    // Long enough that the string (to 4 s after the last shot, 8.1 s) isn't
    // the whole clip.
    await openEditor(tester,
        seconds: 12, overrides: exportToOverlay((plan) => exported = plan));
    await tester.tap(find.text('Export video'));
    await tester.pumpAndSettle();
    await tester.pump(kDoubleTapTimeout);
    expect(find.text('String · 0:08'), findsOneWidget);
    await tester.tap(find.text('Whole video · 0:12'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to Photos'));
    await tester.pumpAndSettle();
    expect((exported!.startMs, exported!.endMs), (0, 12000));
  });

  const clearOfButtons = 'Keep clear of Reels and TikTok buttons';

  testWidgets(
      'a 9:16 clip can keep its overlay clear of the apps\' buttons, in the '
      'preview and in the export', (tester) async {
    HudOptions? exported;
    await openEditor(tester,
        frame: const Size(1080, 1920),
        overrides: exportToOverlay((_) {}, onOptions: (o) => exported = o));
    await tester.tap(find.text('Export video'));
    await tester.pumpAndSettle();
    await tester.pump(kDoubleTapTimeout);
    HudOptions preview() =>
        tester.widget<HudOverlay>(find.byType(HudOverlay)).options;
    expect(preview().clearOfButtons, isFalse);
    await tester.tap(find.text(clearOfButtons));
    await tester.pumpAndSettle();
    expect(preview().clearOfButtons, isTrue);
    await tester.tap(find.text('Save to Photos'));
    await tester.pumpAndSettle();
    expect(exported!.clearOfButtons, isTrue);
  });

  testWidgets('a 16:9 clip isn\'t asked about the apps\' buttons',
      (tester) async {
    await openEditor(tester, frame: const Size(1920, 1080));
    await tester.tap(find.text('Export video'));
    await tester.pumpAndSettle();
    await tester.pump(kDoubleTapTimeout);
    expect(find.text('End card with totals'), findsOneWidget);
    expect(find.text(clearOfButtons), findsNothing);
  });

  testWidgets('a paused editor draws nothing; playing, the timeline follows',
      (tester) async {
    final platform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = _PlayingVideo();
    addTearDown(() => VideoPlayerPlatform.instance = platform);
    // Opening settles: no frame after frame while the video stands still.
    await openEditor(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final timeline =
        tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
    final from = timeline.playheadMs;

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    expect(timeline.playheadMs, greaterThanOrEqualTo(from + 400));

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Closed while the fake platform is still in place.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  /// The editor on a playing video, its timeline flicked and still gliding,
  /// and every seek from here on slow to land.
  Future<(_PlayingVideo, TimelineController)> openGliding(
    WidgetTester tester, {
    bool beep = true,
  }) async {
    final platform = VideoPlayerPlatform.instance;
    final video = _PlayingVideo();
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = platform);
    await openEditor(tester, beep: beep);
    final timeline =
        tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
    await tester.flingFrom(tester.getCenter(find.byType(ShotTimeline)),
        const Offset(-100, 0), 1500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(timeline.motion, TimelineMotion.fling, reason: 'still gliding');
    video.slowSeek = Completer<void>();
    video.asked.clear();
    return (video, timeline);
  }

  /// Lets the slow seeks land, then closes the editor while the fake
  /// platform is still in place.
  Future<void> landAndClose(WidgetTester tester, _PlayingVideo video) async {
    video.slowSeek?.complete();
    video.slowSeek = null;
    await tester.pump();
    if (find.byTooltip('Pause').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('Pause'));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  }

  testWidgets(
      'Play while the timeline glides stops it and plays from there, once '
      'the seek has landed', (tester) async {
    final (video, timeline) = await openGliding(tester);

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    final at = timeline.playheadMs;
    expect(timeline.motion, TimelineMotion.idle);
    await tester.pump(const Duration(milliseconds: 300));
    expect(timeline.playheadMs, at, reason: 'the glide stopped');
    expect(video.asked, [at.round()], reason: 'waiting for the seek');

    video.slowSeek!.complete();
    video.slowSeek = null;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // On from the stop at the video's pace, not the glide's, and with no
    // seek to where the glide would have ended.
    expect(timeline.playheadMs, inInclusiveRange(at + 400, at + 700));
    expect(video.asked, [at.round(), 'play']);

    await landAndClose(tester, video);
  });

  testWidgets('a drag calls off a Play still waiting for its seek',
      (tester) async {
    final (video, _) = await openGliding(tester);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pump();

    video.slowSeek!.complete();
    video.slowSeek = null;
    await tester.pumpAndSettle();
    expect(video.asked, isNot(contains('play')));
    expect(find.byTooltip('Play'), findsOneWidget);

    await landAndClose(tester, video);
  });

  testWidgets(
      'going to the background calls off a Play still waiting for its seek',
      (tester) async {
    final (video, _) = await openGliding(tester);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    video.slowSeek!.complete();
    video.slowSeek = null;
    await tester.pumpAndSettle();
    expect(video.asked, isNot(contains('play')), reason: 'in the background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(video.asked, isNot(contains('play')), reason: 'back in front');
    expect(find.byTooltip('Play'), findsOneWidget);

    await landAndClose(tester, video);
  });

  testWidgets('Back calls off a Play still waiting for its seek',
      (tester) async {
    // Nothing to save yet, so Back asks first and the editor stays.
    final (video, _) = await openGliding(tester, beep: false);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();

    video.slowSeek!.complete();
    video.slowSeek = null;
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    expect(video.asked, isNot(contains('play')));

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a seek that never lands keeps Play waiting a second at most',
      (tester) async {
    final (video, _) = await openGliding(tester);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 990));
    expect(video.asked, isNot(contains('play')));
    await tester.pump(const Duration(milliseconds: 20));
    // From wherever the video is: better than a Play that does nothing.
    expect(video.asked.last, 'play');
    expect(find.byTooltip('Pause'), findsOneWidget);

    await landAndClose(tester, video);
  });

  testWidgets('a seek that fails doesn\'t keep Play from playing',
      (tester) async {
    final (video, _) = await openGliding(tester);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    video.slowSeek!.completeError(PlatformException(code: 'seek'));
    video.slowSeek = null;
    await tester.pump();
    expect(video.asked.last, 'play');
    expect(find.byTooltip('Pause'), findsOneWidget);

    await landAndClose(tester, video);
  });

  testWidgets('Play at the end starts over once the seek there has landed',
      (tester) async {
    final platform = VideoPlayerPlatform.instance;
    final video = _PlayingVideo();
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = platform);
    await openEditor(tester);
    final timeline =
        tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
    timeline.centreOn(7000, animate: false);
    await tester.pump();
    video.slowSeek = Completer<void>();
    video.asked.clear();

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(timeline.playheadMs, 0);
    expect(video.asked, [0], reason: 'waiting for the seek');

    video.slowSeek!.complete();
    video.slowSeek = null;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Only seeks to the start, then play: at the end of the video, play()
    // itself would start over at 0 and add its own seek.
    expect(video.asked.last, 'play');
    expect(video.asked.whereType<int>().toSet(), {0});
    expect(timeline.playheadMs, inInclusiveRange(400, 700));

    await landAndClose(tester, video);
  });

  testWidgets('Back saves the string once', (tester) async {
    await openEditor(tester);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(store.saved, hasLength(1));
  });

  testWidgets('a failed save asks until a button is picked', (tester) async {
    await openEditor(tester);
    store.failNext = true;
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final asking = find.text('Couldn’t save');
    expect(asking, findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(asking, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(asking, findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(store.saved, hasLength(1));
  });

  testWidgets('after a failed save, Leave without saving leaves without it',
      (tester) async {
    await openEditor(tester);
    store.failNext = true;
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(
        find.text('This string couldn’t be saved. Try again, or leave without '
            'saving it.'),
        findsOneWidget);
    await tester.tap(find.text('Leave without saving'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(store.saved, isEmpty);
  });

  /// Out of the app and back, which saves the string.
  Future<void> leaveAppAndReturn(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('going to the background saves the string', (tester) async {
    await openEditor(tester);
    await leaveAppAndReturn(tester);
    expect(store.saved, hasLength(1));
  });

  testWidgets('Next takes the selection along; a drag moves that shot',
      (tester) async {
    final state = await openEditor(tester);
    final before = state().doc.activeShots;
    await selectFirstShot(tester);
    expect(state().selectedId, before[0].id);
    await tester.tap(find.byTooltip('Next marker'));
    await tester.pumpAndSettle();
    expect(state().selectedId, before[1].id);
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(state().doc.shotById(before[0].id)!.ms, before[0].ms);
    expect(state().doc.shotById(before[1].id)!.ms, isNot(before[1].ms));
  });

  testWidgets('a drag while the timeline glides to a shot starts at the shot',
      (tester) async {
    final state = await openEditor(tester);
    final shot = state().doc.activeShots[2];
    // A tap chooses it and glides the timeline there; the finger lands a
    // frame later.
    await tapShot(tester, 3);
    await tester.pump(const Duration(milliseconds: 16));
    expect(state().selectedId, shot.id);
    final timeline =
        tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
    expect(timeline.motion, TimelineMotion.settle, reason: 'still gliding');
    // Far enough to start the gesture: the shot moves 60 px later.
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pumpAndSettle();
    final moved = 60 / timeline.pxPerSecond * 1000;
    // Give or take the snap to a nearby onset on release.
    expect(state().doc.shotById(shot.id)!.ms, closeTo(shot.ms + moved, 60));
  });

  testWidgets(
      'a drag moves a new shot until Done; after Done it scrolls past the shot',
      (tester) async {
    final state = await openEditor(tester);
    final timeline =
        tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
    const hint = 'Drag the timeline to move this shot.';
    expect(find.text('Done'), findsNothing);
    expect(find.text(hint), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Shot'));
    await tester.pumpAndSettle();
    final added = state().selected!;
    expect(added.ms, timeline.playheadMs.round());
    expect(find.text(hint), findsOneWidget);

    // Not placed yet: the shot rides along with the timeline.
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pumpAndSettle();
    final placed = state().doc.shotById(added.id)!.ms;
    expect(placed, isNot(added.ms));
    expect(state().selectedId, added.id);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(state().selectedId, isNull);
    expect(state().doc.shotById(added.id)!.ms, placed);
    expect(find.text('Done'), findsNothing);
    expect(find.text(hint), findsNothing);

    // Placed: the same drag now scrolls, and the shot stays behind.
    final from = timeline.playheadMs;
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(timeline.playheadMs, greaterThan(from + 100));
    expect(state().selectedId, isNull);
    expect(state().doc.shotById(added.id)!.ms, placed);
  });

  testWidgets('a double tap on Done adds no second shot', (tester) async {
    final state = await openEditor(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Shot'));
    await tester.pumpAndSettle();
    final shots = state().doc.shots.length;
    // + Shot comes up where Done was: the second tap lands on it, with the
    // playhead still on the shot just placed.
    final at = tester.getCenter(find.widgetWithText(FilledButton, 'Done'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    expect(
        tester.getRect(find.widgetWithText(FilledButton, 'Shot')).contains(at),
        isTrue);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(state().doc.shots, hasLength(shots));
    expect(state().selectedId, isNull);

    // Away from the shot, + Shot adds one again.
    await tester.drag(find.byType(ShotTimeline), const Offset(-60, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Shot'));
    await tester.pumpAndSettle();
    expect(state().doc.shots, hasLength(shots + 1));
  });

  testWidgets('a shot tapped on the timeline gets Done and the hint too',
      (tester) async {
    final state = await openEditor(tester);
    await selectFirstShot(tester);
    final shot = state().selected!;
    expect(find.text('Drag the timeline to move this shot.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(state().selectedId, isNull);
    expect(state().doc.shotById(shot.id)!.ms, shot.ms);
    // Back to Set START and + Shot.
    expect(find.widgetWithText(FilledButton, 'Shot'), findsOneWidget);
  });

  /// A phone of [size] dp with a status bar and a 3-button navigation bar.
  const statusBar = 24.0, navigationBar = 48.0;
  Future<void> usePhone(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 3;
    tester.view.padding =
        const FakeViewPadding(top: statusBar * 3, bottom: navigationBar * 3);
    tester.view.viewPadding = tester.view.padding;
    await tester.pumpAndSettle();
  }

  /// Where the video ends: its height plus the status bar's.
  double videoBottom(WidgetTester tester) =>
      tester.getTopLeft(find.byType(EditorTransport)).dy;

  // By icon, so it reads the same in every language. Russian has the
  // tallest panel: its hint takes two lines.
  final addShot = find.widgetWithIcon(FilledButton, Icons.add);
  final done = find.widgetWithIcon(FilledButton, Icons.check);
  final export = find.widgetWithIcon(FilledButton, Icons.movie_outlined);

  /// The video's foot and the tops of the timeline and the panel: nothing of
  /// it may move when a shot is selected.
  List<double> tops(WidgetTester tester) => [
        videoBottom(tester),
        tester.getTopLeft(find.byType(ShotTimeline)).dy,
        tester.getTopLeft(find.byType(MarkerPanel)).dy,
      ];
  final sensitivity = find.byType(SensitivitySelector);

  for (final (size, language) in const [
    (Size(360, 640), 'en'),
    (Size(360, 640), 'ru'),
    (Size(360, 690), 'ru'),
    (Size(360, 592), 'de'),
  ]) {
    testWidgets(
        'on a short screen ($size, $language) the video is smaller, '
        'Sensitivity and Export are whole and nothing moves when a shot is '
        'selected', (tester) async {
      final state = await openEditor(tester, language: language);
      await usePhone(tester, size);
      final bottom = size.height - navigationBar;
      expect(tester.takeException(), isNull);
      expect(tester.getRect(export).bottom, lessThanOrEqualTo(bottom));
      // With its row of buttons (Back, the eye, the menu) whole.
      final before = tops(tester);
      expect(before[0], greaterThanOrEqualTo(statusBar + 56));
      // Right above Export, all of it: nothing to scroll.
      void expectSensitivity() => expect(tester.getRect(sensitivity).bottom,
          moreOrLessEquals(tester.getRect(export).top - 8));
      expectSensitivity();

      // The panel of a selected shot takes the place of both.
      final shots = state().doc.shots.length;
      final lastShot = state().doc.lastShotId;
      final at = tester.getCenter(addShot);
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(done, findsOneWidget);
      expect(sensitivity, findsNothing);
      expect(tops(tester), before);
      expect(tester.getRect(export).bottom, lessThanOrEqualTo(bottom));
      expect(tester.getRect(find.byType(MarkerPanel)).bottom,
          lessThan(tester.getRect(export).top));

      // A second tap on the same spot finds Done there, not Last shot.
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(state().selectedId, isNull);
      expect(state().doc.shots, hasLength(shots + 1));
      expect(state().doc.lastShotId, lastShot);
      expect(tops(tester), before);
      expectSensitivity();
    });
  }

  /// Opens the export options, and waits until a tap on Save counts.
  Future<void> openExport(WidgetTester tester) async {
    await tester.tap(export);
    await tester.pump();
    await tester.pump(kDoubleTapTimeout);
  }

  final options = find.byType(ExportOptions);
  final buttons = find.byType(ExportButtons);
  final picture = find.byType(HudOverlay);

  for (final (size, language) in const [
    (Size(360, 780), 'en'),
    (Size(360, 640), 'en'),
    (Size(360, 640), 'fr'),
  ]) {
    testWidgets(
        'the export options come in place of the tools, in full, under a '
        'larger video ($size, $language)', (tester) async {
      await openEditor(tester,
          language: language, frame: const Size(1080, 1920));
      await usePhone(tester, size);
      final before = tester.getRect(picture);
      await openExport(tester);
      expect(tester.takeException(), isNull);

      // From the top: the video, the options, the buttons.
      final video = tester.getRect(picture);
      expect(video.height, greaterThan(before.height * 1.3));
      expect(video.top, greaterThanOrEqualTo(statusBar));
      expect(video.bottom, lessThanOrEqualTo(tester.getRect(options).top));
      expect(tester.getRect(options).bottom,
          lessThanOrEqualTo(tester.getRect(buttons).top));
      expect(tester.getRect(buttons).bottom,
          lessThanOrEqualTo(size.height - navigationBar));
      expect(find.byType(ShotTimeline), findsNothing);
      expect(find.byType(MarkerPanel), findsNothing);
      expect(export, findsNothing);
      // Over the video only Back.
      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
      expect(find.byType(PopupMenuButton<bool>), findsNothing);
    });
  }

  testWidgets(
      'with the largest text on a small phone the video keeps a good third of '
      'the screen and the options scroll', (tester) async {
    await openEditor(tester, language: 'ru', frame: const Size(1080, 1920));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await usePhone(tester, const Size(360, 640));
    await openExport(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(picture).bottom, greaterThanOrEqualTo(640 / 3));
    final last = find.byType(SwitchListTile).last;
    expect(
        tester.getRect(last).bottom, greaterThan(tester.getRect(buttons).top),
        reason: 'the case it is for');
    await tester.drag(options, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getRect(last).bottom,
        lessThanOrEqualTo(tester.getRect(buttons).top));
  });

  testWidgets(
      'Back leaves the export options for the tools, not the editor, and '
      'saves nothing', (tester) async {
    await openEditor(tester);
    for (final back in [
      () => tester.tap(find.byTooltip('Back')),
      () => tester.binding.handlePopRoute(),
    ]) {
      await openExport(tester);
      expect(options, findsOneWidget);
      await back();
      await tester.pumpAndSettle();
      expect(options, findsNothing);
      expect(find.byType(ShotTimeline), findsOneWidget);
      expect(store.saved, isEmpty);
    }
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a screen reader hears that the export options opened',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await openEditor(tester);
    await openExport(tester);
    expect(
      tester.getSemantics(options),
      isSemantics(label: 'Export video', scopesRoute: true, namesRoute: true),
    );
    semantics.dispose();
  });

  testWidgets('the Undo of a deleted shot is over once the export options open',
      (tester) async {
    await openEditor(tester);
    await usePhone(tester, const Size(360, 780));
    await deleteFirstShot(tester);
    // The bar covers Export but for its upper edge.
    final edge = tester.getRect(export).topCenter + const Offset(0, 4);
    expect(tester.getRect(find.byType(SnackBar)).top, greaterThan(edge.dy));
    await tester.tapAt(edge);
    await tester.pumpAndSettle();
    expect(options, findsOneWidget);
    expect(undoBar, findsNothing);
  });

  testWidgets('the export options show the overlay also where it was hidden',
      (tester) async {
    await openEditor(tester, frame: const Size(1080, 1920));
    await tester.tap(find.byTooltip('Hide overlay'));
    await tester.pumpAndSettle();
    expect(picture, findsNothing);
    await openExport(tester);
    expect(picture, findsOneWidget);
  });

  testWidgets(
      'what the apps cover shows with the export options of a tall clip only',
      (tester) async {
    await openEditor(tester, frame: const Size(1080, 1920));
    expect(find.byType(ClearAreaHint), findsNothing);
    await openExport(tester);
    expect(find.byType(ClearAreaHint), findsOneWidget);
    expect(tester.getRect(find.byType(ClearAreaHint)), tester.getRect(picture));
    await tester.pumpWidget(const SizedBox());

    await openEditor(tester, frame: const Size(1920, 1080));
    await openExport(tester);
    expect(find.byType(ClearAreaHint), findsNothing);
  });

  testWidgets(
      'a double tap on Export video only opens the options, one on Save '
      'exports once', (tester) async {
    var exports = 0;
    await openEditor(tester, overrides: exportToOverlay((_) => exports++));
    await usePhone(tester, const Size(360, 780));
    final at = tester.getCenter(export);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    final save = find.widgetWithText(FilledButton, 'Save to Photos');
    expect(tester.getRect(save).contains(at), isTrue);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(exports, 0);
    expect(options, findsOneWidget);

    await tester.pump(kDoubleTapTimeout);
    // The second tap comes while the string is being saved.
    store.slow = Completer<void>();
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(save);
    await tester.pump();
    // Nor does Back undo what has begun: its dialog has Cancel.
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(options, findsOneWidget);
    expect(exports, 0);
    store.slow!.complete();
    await tester.pumpAndSettle();
    expect(exports, 1);
    // Over (cancelled here): the editor's tools again.
    expect(options, findsNothing);
    expect(find.byType(ShotTimeline), findsOneWidget);
  });

  testWidgets(
      'shots found for a new sensitivity after the options opened are in the '
      'export too', (tester) async {
    final analyzer = _SlowAnalyzer();
    final state = await openEditor(tester,
        frame: const Size(1080, 1920),
        overrides: [clipAnalyzerProvider.overrideWithValue(analyzer)]);
    List<int> shown() => [
          for (final s
              in tester.widget<HudOverlay>(picture).string.string.shots)
            s.timeMs,
        ];
    final before = shown();
    await tester.tap(find.text('More'));
    await tester.pump();
    await openExport(tester);
    expect(shown(), before);

    // One shot more.
    analyzer.findOneMore();
    await tester.pumpAndSettle();
    expect(options, findsOneWidget);
    expect(shown(), hasLength(before.length + 1));
    expect(shown(), [for (final s in state().doc.toShots()) s.timeMs]);
  });

  group('the export that plays behind the options', () {
    late _PlayingVideo video;
    late TimelineController timeline;
    late HudString string;

    /// The options open on a playing video, before the first shot.
    Future<void> openPlaying(WidgetTester tester) async {
      final platform = VideoPlayerPlatform.instance;
      video = _PlayingVideo();
      VideoPlayerPlatform.instance = video;
      addTearDown(() => VideoPlayerPlatform.instance = platform);
      final state = await openEditor(tester);
      timeline =
          tester.widget<ShotTimeline>(find.byType(ShotTimeline)).controller;
      video.asked.clear();
      await openExport(tester);
      final doc = state().doc;
      string = tester.widget<HudOverlay>(picture).string;
      expect(string.shotCount, doc.activeShots.length);
      expect(video.asked.last, 'play');
      expect(timeline.playheadMs, lessThan(string.shotMs(0)));
      video.asked.clear();
    }

    /// Closes the editor while the fake platform is still in place.
    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    }

    testWidgets('goes to where a changed choice can be seen, then on',
        (tester) async {
      await openPlaying(tester);
      // No shot yet, so no splits: on to the middle of the string.
      await tester.tap(find.text('Full'));
      await tester.pump();
      await tester.pump();
      final middle = string.shotMs(string.shotCount ~/ 2);
      expect(video.asked.toSet(), {middle, 'play'});
      expect(video.asked.last, 'play');
      video.asked.clear();

      // Seen right here.
      await tester.tap(find.text('Clock'));
      await tester.tap(find.byTooltip('Bottom right'));
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(video.asked, isEmpty);
      expect(timeline.playheadMs, greaterThanOrEqualTo(middle));

      // The end card turned on again: on to its fade in.
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tester.pump();
      expect(video.asked.toSet(), {
        string.endMs + HudMoment.endCardDelayMs - HudMoment.endCardLeadMs,
        'play',
      });
      await close(tester);
    });

    testWidgets('waits there for a slow seek, whatever the player reports',
        (tester) async {
      await openPlaying(tester);
      video.slowSeek = Completer<void>();
      await tester.tap(find.text('Full'));
      await tester.pump();
      final middle = string.shotMs(string.shotCount ~/ 2);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(timeline.playheadMs, moreOrLessEquals(middle.toDouble()));
      }
      video.slowSeek!.complete();
      video.slowSeek = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(timeline.playheadMs, greaterThan(middle));
      await close(tester);
    });

    testWidgets('starts over at its end, and for another length',
        (tester) async {
      await openPlaying(tester);
      final from = math.max(0, string.startMs - ExportPlan.leadInMs);
      await tester.pump(const Duration(seconds: 8));
      expect(video.asked.toSet(), {from, 'play'});
      video.asked.clear();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.textContaining('Whole video'));
      await tester.pump();
      await tester.pump();
      expect(video.asked.toSet(), {0, 'play'});
      await close(tester);
    });

    testWidgets(
        'stops in the background, also on its way back to its start, and '
        'plays on in front', (tester) async {
      await openPlaying(tester);
      void go(List<AppLifecycleState> states) =>
          states.forEach(tester.binding.handleAppLifecycleStateChanged);
      video.slowSeek = Completer<void>();
      await tester.tap(find.text('Full'));
      await tester.pump();
      go(const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      video.asked.clear();
      video.slowSeek!.complete();
      video.slowSeek = null;
      await tester.pump(const Duration(milliseconds: 100));
      expect(video.asked, isNot(contains('play')));
      video.asked.clear();
      go(const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(video.asked, ['play']);
      await close(tester);
    });

    testWidgets('stops with the options', (tester) async {
      await openPlaying(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      // At once, not only at the end of the clip.
      expect(find.byTooltip('Play'), findsOneWidget);
      final at = timeline.playheadMs;
      await tester.pumpAndSettle();
      expect(timeline.playheadMs, at);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    });
  });

  group('while the export makes its video', () {
    late _PlayingVideo video;
    late _Stills stills;
    final still = find.byWidgetPredicate((w) => w is RawImage);

    /// The options open on a playing video, [choose] there, and Save tapped.
    Future<void> startExport(
      WidgetTester tester, {
      bool picture = true,
      bool playable = true,
      Size? frame,
      Future<void> Function()? choose,
    }) async {
      final platform = VideoPlayerPlatform.instance;
      video = _PlayingVideo()..failOpen = !playable;
      VideoPlayerPlatform.instance = video;
      addTearDown(() => VideoPlayerPlatform.instance = platform);
      // Any picture the engine can decode does.
      final png = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawPaint(Paint());
        final image = await recorder.endRecording().toImage(16, 9);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return bytes!.buffer.asUint8List();
      });
      stills = _Stills(picture ? png : null);
      _HeldExport.job = null;
      await openEditor(tester, frame: frame, overrides: [
        clipAudioSourceProvider.overrideWithValue(stills),
        videoExportProvider.overrideWith(_HeldExport.new),
      ]);
      await openExport(tester);
      await choose?.call();
      await tester.tap(find.text('Save to Photos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_HeldExport.job, isNotNull);
      expect(video.alive, playable ? {0} : isEmpty);
    }

    /// Lets the still be decoded and players go, which is real work.
    Future<void> settleStill(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    Future<bool> released(WidgetTester tester) async {
      var done = false;
      unawaited(_HeldExport.job!.playerReleased!.then((_) => done = true));
      await tester.pump();
      return done;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      await settleStill(tester);
      expect(video.alive, isEmpty);
    }

    testWidgets(
        'the player is gone, a still in its place; then it is back at the '
        'same spot', (tester) async {
      await startExport(tester);
      expect(await released(tester), isFalse);
      stills.ready.complete();
      await settleStill(tester);
      expect(await released(tester), isTrue);
      expect(video.alive, isEmpty);
      expect(find.byType(VideoPlayer), findsNothing);
      expect(still, findsOneWidget);

      // To the background and back: nothing touches the player that's gone.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(tester.takeException(), isNull);

      video.asked.clear();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump();
      expect(video.alive, {1});
      expect(video.asked, stills.asked);
      // The still stays until the new player has its picture.
      expect(still, findsOneWidget);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(still, findsNothing);
      expect(find.byType(VideoPlayer), findsOneWidget);

      // The new player works like the first.
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      expect(video.asked.last, 'play');
      await tester.tap(find.byTooltip('Pause'));
      await close(tester);
    });

    testWidgets(
        'Play stays on while the player comes back, and a tap then plays once '
        'it is there', (tester) async {
      await startExport(tester);
      stills.ready.complete();
      await settleStill(tester);
      video.asked.clear();
      video.slowOpen = Completer<void>();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final play = find.ancestor(
          of: find.byIcon(Icons.play_arrow), matching: find.byType(IconButton));
      expect(tester.widget<IconButton>(play).onPressed, isNotNull);
      await tester.tap(play);
      await tester.pump(const Duration(milliseconds: 100));
      expect(video.asked, isEmpty);

      video.slowOpen!.complete();
      video.slowOpen = null;
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(video.asked, [stills.asked.single, 'play']);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Pause'));
      await close(tester);
    });

    testWidgets('what the apps cover stays faded when the player goes',
        (tester) async {
      final hint = find.byType(ClearAreaHint);
      double opacity() => tester
          .widget<AnimatedOpacity>(
              find.descendant(of: hint, matching: find.byType(AnimatedOpacity)))
          .opacity;
      await startExport(
        tester,
        frame: const Size(1080, 1920),
        choose: () async {
          await tester.tap(find.text('Keep clear of Reels and TikTok buttons'));
          await tester.pump();
          expect(opacity(), 1);
          await tester.pump(ClearAreaHint.shownFor);
          await tester.pump();
        },
      );
      expect(opacity(), 0);
      stills.ready.complete();
      await settleStill(tester);
      expect(await released(tester), isTrue);
      expect(find.byType(VideoPlayer), findsNothing);
      expect(opacity(), 0);
      await tester.tap(find.text('Cancel'));
      await close(tester);
    });

    testWidgets('cancelled before the still is there, the player stays',
        (tester) async {
      await startExport(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      stills.ready.complete();
      await settleStill(tester);
      expect(video.alive, {0});
      expect(still, findsNothing);
      expect(find.byType(VideoPlayer), findsOneWidget);
      await close(tester);
    });

    testWidgets('a phone that can\'t make a still lets go of the player too',
        (tester) async {
      await startExport(tester, picture: false);
      stills.ready.complete();
      await settleStill(tester);
      expect(await released(tester), isTrue);
      expect(video.alive, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(video.alive, {1});
      await close(tester);
    });

    testWidgets('a clip the phone can\'t play is exported all the same',
        (tester) async {
      await startExport(tester, playable: false);
      stills.ready.complete();
      await settleStill(tester);
      expect(await released(tester), isTrue);
      expect(still, findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(still, findsNothing);
      await close(tester);
    });

    testWidgets('a still that never comes holds up the export 3 s at most',
        (tester) async {
      await startExport(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(await released(tester), isFalse);
      await tester.pump(const Duration(seconds: 1));
      await settleStill(tester);
      expect(await released(tester), isTrue);
      expect(video.alive, isEmpty);
      await tester.tap(find.text('Cancel'));
      await close(tester);
    });

    testWidgets('a second export right after the first keeps its still',
        (tester) async {
      await startExport(tester);
      stills.ready.complete();
      await settleStill(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(video.alive, {1});

      // The first still is on screen yet, its player only just open.
      await tester.tap(find.text('Export video'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(find.text('Save to Photos'));
      await tester.pump();
      await settleStill(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(video.alive, isEmpty);
      expect(still, findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(video.alive, {2});
      expect(still, findsNothing);
      await close(tester);
    });
  });

  /// A string saved from this clip, with its label, notes and penalty set
  /// in Review.
  final savedString = TimerString(
    id: 7,
    createdAt: DateTime(2026, 10, 21),
    drillMode: DrillMode.standard,
    delayMode: DelayMode.instant,
    delayUsedMs: 0,
    pars: const [],
    shots: [Shot(index: 0, timeMs: 1500), Shot(index: 1, timeMs: 1900)],
    label: 'Bill drill',
    notes: 'slow draw',
    penaltyMs: 2000,
    source: StringSource.video,
    videoStartMs: 1000,
  );

  testWidgets(
      'the video gets the room the panels leave, more of it on a reopened '
      'string, which has no Sensitivity', (tester) async {
    await openEditor(tester);
    await usePhone(tester, const Size(360, 780));
    final fresh = videoBottom(tester);
    // The share it had while the stats were under it.
    expect(fresh, greaterThan(statusBar + 780 * 0.3));
    expect(sensitivity, findsOneWidget);
    expect(tester.getRect(export).bottom, 780 - navigationBar - 8);

    await tester.pumpWidget(const SizedBox());
    await openEditor(tester, saved: savedString);
    await usePhone(tester, const Size(360, 780));
    expect(sensitivity, findsNothing);
    final before = tops(tester);
    expect(before[0], greaterThan(fresh));
    await selectFirstShot(tester);
    expect(tops(tester), before);
    // The panel of a selected shot ends right above Export.
    expect(tester.getRect(find.byType(MarkerPanel)).bottom,
        moreOrLessEquals(tester.getRect(export).top - 8));
  });

  testWidgets(
      'nothing above the panel moves when START is set on a clip without a '
      'beep', (tester) async {
    final state = await openEditor(tester, beep: false);
    await usePhone(tester, const Size(360, 780));
    const hint = 'No beep found. Play to the beep and tap Set START.';
    expect(find.text(hint), findsOneWidget);
    final before = tops(tester);
    await tester.tap(find.text('Set START'));
    await tester.pumpAndSettle();
    expect(state().doc.startMs, isNotNull);
    expect(find.text(hint), findsNothing);
    expect(tops(tester), before);
    expect(sensitivity, findsOneWidget);
  });

  testWidgets(
      'with the largest text on a small phone the buttons over the video stay '
      'whole and Sensitivity can be scrolled to', (tester) async {
    await openEditor(tester, language: 'ru');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await usePhone(tester, const Size(360, 640));
    expect(tester.takeException(), isNull);
    expect(videoBottom(tester), greaterThanOrEqualTo(statusBar + 56));
    expect(tester.getRect(sensitivity).bottom,
        greaterThan(tester.getRect(export).top),
        reason: 'the case it is for');
    await tester.drag(find.byType(MarkerPanel), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getRect(sensitivity).bottom,
        lessThanOrEqualTo(tester.getRect(export).top));

    await tapShot(tester, 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(done, findsOneWidget);
  });

  testWidgets(
      'no stats, no shot list and nothing to type: only markers, Sensitivity '
      'and Export', (tester) async {
    await openEditor(tester);
    expect(find.byType(StringSummaryGrid), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('Remove 1 s of penalty'), findsNothing);
    expect(sensitivity, findsOneWidget);
  });

  testWidgets(
      'a reopened string keeps its label, notes and penalty, on the end card '
      'and when it is saved', (tester) async {
    await openEditor(tester, saved: savedString, frame: const Size(1920, 1080));
    final shown =
        tester.widget<HudOverlay>(find.byType(HudOverlay)).string.string;
    expect(shown.label, 'Bill drill');
    expect(shown.penaltyMs, 2000);

    await deleteFirstShot(tester);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final s = store.saved.last;
    expect(s.shots, hasLength(1));
    expect((s.label, s.notes, s.penaltyMs), ('Bill drill', 'slow draw', 2000));
  });

  /// What a screen reader finds on the time readout.
  SemanticsNode readout(WidgetTester tester) => tester.getSemantics(find
      .descendant(of: find.byType(EditorTransport), matching: find.byType(Text))
      .first);

  testWidgets('a screen reader reads out the marker Next and Previous land on',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final state = await openEditor(tester);
    final shots = state().doc.activeShots;
    final start = state().doc.startMs!;
    String seconds(int i) => ((shots[i].ms - start) / 1000).toStringAsFixed(3);
    // Between markers it is the time, and nothing speaks up by itself. The
    // editor opens at the clip's first frame, START less than 1.5 s on.
    expect(
        readout(tester),
        isSemantics(
          label: '\u2212${(start / 1000).toStringAsFixed(3)}s\nfrom START',
          isLiveRegion: false,
        ));

    await tester.tap(find.byTooltip('Next marker'));
    await tester.pumpAndSettle();
    expect(readout(tester), isSemantics(label: 'START', isLiveRegion: true));

    await tester.tap(find.byTooltip('Next marker'));
    // Not on the way there.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(readout(tester), isSemantics(isLiveRegion: false));
    await tester.pumpAndSettle();
    expect(
        readout(tester),
        isSemantics(
          label: 'Shot 1 of ${shots.length}, ${seconds(0)} seconds',
          isLiveRegion: true,
        ));

    await tester.tap(find.byTooltip('Next marker'));
    await tester.pumpAndSettle();
    expect(readout(tester).label,
        'Shot 2 of ${shots.length}, ${seconds(1)} seconds');
    await tester.tap(find.byTooltip('Previous marker'));
    await tester.pumpAndSettle();
    expect(readout(tester).label,
        'Shot 1 of ${shots.length}, ${seconds(0)} seconds');
    // The buttons select nothing by themselves.
    expect(state().selectedId, isNull);
    semantics.dispose();
  });

  testWidgets('a dragged shot is read out where it is put down, not on the way',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final state = await openEditor(tester);
    await selectFirstShot(tester);
    final from = state().selected!.ms;
    expect(readout(tester), isSemantics(isLiveRegion: true));

    final finger =
        await tester.startGesture(tester.getCenter(find.byType(ShotTimeline)));
    for (var i = 0; i < 3; i++) {
      await finger.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 50));
      // The shot rides under the playhead: it is on a marker all the way.
      if (i > 0) expect(readout(tester), isSemantics(isLiveRegion: false));
    }
    await finger.up();
    await tester.pumpAndSettle();
    final ms = state().selected!.ms;
    expect(ms, greaterThan(from));
    final seconds = (ms - state().doc.startMs!) / 1000;
    expect(
        readout(tester),
        isSemantics(
          label: 'Shot 1 of ${state().doc.activeShots.length}, '
              '${seconds.toStringAsFixed(3)} seconds',
          isLiveRegion: true,
        ));
    semantics.dispose();
  });

  testWidgets('the time read out has the language\'s own decimal sign',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final state = await openEditor(tester, language: 'de');
    final doc = state().doc;
    await tapShot(tester, 1);
    await tester.pumpAndSettle();
    final ms = doc.activeShots.first.ms - doc.startMs!;
    expect(
        readout(tester).label,
        'Schuss 1 von ${doc.activeShots.length}, '
        '${(ms / 1000).toStringAsFixed(3).replaceFirst('.', ',')} Sekunden');
    semantics.dispose();
  });

  testWidgets('Back asks first while there is nothing to save', (tester) async {
    await openEditor(tester, beep: false);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsNothing);
    // The system's Back (on Android, an edge swipe on the timeline) too.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(store.saved, isEmpty);
  });

  Future<void> tapDeleteString(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete string'));
    await tester.pumpAndSettle();
  }

  testWidgets('Delete string asks first, with a red Delete', (tester) async {
    await openEditor(tester);
    await leaveAppAndReturn(tester);
    expect(store.saved, hasLength(1));

    await tapDeleteString(tester);
    expect(find.text('Delete this string?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.deleted, isEmpty);
    expect(find.text('open'), findsNothing);

    await tapDeleteString(tester);
    final delete = find.widgetWithText(FilledButton, 'Delete');
    final scheme = Theme.of(tester.element(delete)).colorScheme;
    expect(
        tester.widget<FilledButton>(delete).style?.backgroundColor?.resolve({}),
        scheme.error);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(store.deleted, [1]);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('Delete string leaves at once while nothing is saved',
      (tester) async {
    await openEditor(tester);
    await tapDeleteString(tester);
    expect(find.text('open'), findsOneWidget);
    expect(store.saved, isEmpty);
    expect(store.deleted, isEmpty);
  });

  testWidgets('a delete that fails says so, and Back still works',
      (tester) async {
    await openEditor(tester);
    await leaveAppAndReturn(tester);
    store.failDelete = true;
    await tapDeleteString(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('The string couldn’t be deleted. Try again.'),
        findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('Export waits while the string couldn\'t be saved',
      (tester) async {
    ExportPlan? exported;
    await openEditor(tester,
        overrides: exportToOverlay((plan) => exported = plan));
    store.failNext = true;
    await tester.tap(find.text('Export video'));
    await tester.pumpAndSettle();
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(find.text('Save to Photos'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save'), findsOneWidget);
    expect(exported, isNull);
    await tester.tap(find.text('Export anyway'));
    await tester.pumpAndSettle();
    expect(exported, isNotNull);
    expect(store.saved, isEmpty);
  });
}
