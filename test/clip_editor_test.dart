// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/clip_editor_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/video_providers.dart';
import 'package:simple_shot_timer/services/video/analyzed_clip.dart';
import 'package:simple_shot_timer/services/video/clip_analyzer.dart';
import 'package:simple_shot_timer/services/video/clip_analyzer_runner.dart';
import 'package:simple_shot_timer/services/video/clip_audio_source.dart';
import 'package:simple_shot_timer/services/video/marker_doc.dart';
import 'package:simple_shot_timer/services/video/video_string_store.dart';
import 'package:simple_shot_timer/services/video/video_work_dir.dart';

import 'clip_fixtures.dart';

class _MemoryStore implements VideoStringStore {
  final inserted = <TimerString>[];
  final updated = <TimerString>[];
  final deleted = <int>[];
  var failNext = false;

  /// Thrown by every write while set.
  Object? failWith;
  Duration writeTime = Duration.zero;

  @override
  Future<TimerString> insertString(TimerString s,
      {required int historyCap}) async {
    if (writeTime > Duration.zero) await Future<void>.delayed(writeTime);
    if (failWith != null) throw failWith!;
    if (failNext) {
      failNext = false;
      throw Exception('disk full');
    }
    inserted.add(s);
    return s.copyWith(id: 41 + inserted.length);
  }

  @override
  Future<void> updateVideoString(TimerString s) async {
    if (writeTime > Duration.zero) await Future<void>.delayed(writeTime);
    if (failWith != null) throw failWith!;
    updated.add(s);
  }

  /// Fails every delete while set.
  var failDelete = false;

  @override
  Future<void> deleteString(int id) async {
    if (failDelete) throw Exception('database locked');
    deleted.add(id);
  }
}

class _FakeSession extends VideoSession {
  _FakeSession() : super(Directory('session'));

  var disposed = false;

  @override
  Future<void> dispose() async => disposed = true;
}

class _SlowAnalyzer implements ClipAnalyzerRunner {
  final delays = <ShotSensitivity, Duration>{};

  /// Thrown by the next detection, then cleared.
  Object? failNext;

  @override
  Future<ClipAnalysis> analyze(String pcmPath, int sampleRate) =>
      throw UnimplementedError();

  @override
  Future<ClipAnalysis> resense(ClipAnalysis a, ShotSensitivity s) async {
    await Future<void>.delayed(delays[s] ?? Duration.zero);
    final failure = failNext;
    failNext = null;
    if (failure != null) throw failure;
    return a.withSensitivity(s);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final withBeep = analyzePcm(
    syntheticClip(extra: (x) => addBeep(x, 1.0, 300)),
    clipSampleRate,
  );
  final noBeep = analyzePcm(syntheticClip(), clipSampleRate);
  final recorded = DateTime.utc(2026, 10, 20, 9, 15, 30);
  final importedAt = DateTime(2026, 10, 23, 14);

  late SharedPreferences prefs;
  late _MemoryStore store;
  late _SlowAnalyzer analyzer;
  late _FakeSession session;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = _MemoryStore();
    analyzer = _SlowAnalyzer();
    session = _FakeSession();
  });

  ClipEditorArgs args(ClipAnalysis analysis, {TimerString? saved}) =>
      ClipEditorArgs(
        clip: AnalyzedClip(
          info: ClipInfo(
            hasAudio: true,
            durationMs: 7000,
            videoMime: 'video/hevc',
            creationTime: recorded,
          ),
          analysis: analysis,
          audioOriginMs: 0,
        ),
        session: session,
        importedAt: importedAt,
        saved: saved,
      );

  /// Runs [script] against an editor on a fake clock.
  void run(
    ClipEditorArgs a,
    void Function(FakeAsync async, ClipEditorNotifier editor,
            ClipEditorState Function() state)
        script,
  ) {
    fakeAsync((async) {
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        videoStringStoreProvider.overrideWithValue(store),
        clipAnalyzerProvider.overrideWithValue(analyzer),
      ]);
      final sub = container.listen(clipEditorProvider(a), (_, __) {});
      script(
        async,
        container.read(clipEditorProvider(a).notifier),
        () => container.read(clipEditorProvider(a)),
      );
      sub.close();
      container.dispose();
      async.flushMicrotasks();
    });
  }

  group('saving', () {
    test('leaving without START saves nothing', () {
      run(args(noBeep), (async, editor, state) {
        expect(state().doc.startMs, isNull);
        editor.flush();
        async.flushMicrotasks();
        expect(store.inserted, isEmpty);
      });
    });

    test('leaving with START and shots saves the string once', () {
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        editor.flush();
        async.flushMicrotasks();
        final s = store.inserted.single;
        expect(s.isVideo, isTrue);
        expect(s.drillMode, DrillMode.standard);
        expect(s.createdAt, importedAt);
        expect(s.videoStartMs, closeTo(1000, 5));
        expect(s.videoDurationMs, 7000);
        expect(s.videoRecordedAt, recorded);
        expect(s.shots.map((x) => x.timeMs / 1000),
            [for (final t in referenceShotTimes) closeTo(t - 1, 0.006)]);
        expect(state().saveStatus, SaveStatus.saved);
        expect(state().savedId, 42);
      });
    });

    test('after the first save, edits autosave once they settle', () {
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.flushMicrotasks();
        editor.setStart(900);
        async.elapse(const Duration(milliseconds: 300));
        editor.addShot(6000);
        async.elapse(const Duration(milliseconds: 300));
        expect(store.updated, isEmpty);
        async.elapse(const Duration(milliseconds: 400));
        final s = store.updated.single;
        expect(s.id, 42);
        expect(s.videoStartMs, 900);
        expect(s.shots.last.manual, isTrue);
      });
    });

    test('an edit during a write is saved by the next one', () {
      store.writeTime = const Duration(milliseconds: 200);
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.elapse(const Duration(milliseconds: 100));
        editor.setStart(900);
        async.elapse(const Duration(milliseconds: 150));
        expect(state().saveStatus, SaveStatus.unsaved);
        async.elapse(const Duration(seconds: 1));
        expect(store.updated.single.videoStartMs, 900);
        expect(state().saveStatus, SaveStatus.saved);
      });
    });

    test('a failed save is retried on the next flush', () {
      store.failNext = true;
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.flushMicrotasks();
        expect(state().saveStatus, SaveStatus.failed);
        editor.flush();
        async.flushMicrotasks();
        expect(store.inserted, hasLength(1));
        expect(state().saveStatus, SaveStatus.saved);
      });
    });

    test('Discard deletes the saved string and stops saving', () {
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.flushMicrotasks();
        editor.addShot(6000);
        editor.discard();
        async.elapse(const Duration(seconds: 1));
        expect(store.deleted, [42]);
        expect(store.updated, isEmpty);
      });
    });

    test('after a Discard that failed, edits are saved again', () {
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.flushMicrotasks();
        store.failDelete = true;
        Object? error;
        editor.discard().catchError((Object e) => error = e);
        async.flushMicrotasks();
        expect(error, isA<Exception>());
        expect(store.deleted, isEmpty);
        editor.addShot(6000);
        async.elapse(const Duration(seconds: 1));
        expect(store.updated.single.shots.last.manual, isTrue);
      });
    });

    test('a flush after Discard saves nothing', () {
      run(args(withBeep), (async, editor, state) {
        editor.discard();
        editor.flush();
        async.elapse(const Duration(seconds: 1));
        expect(store.inserted, isEmpty);
        expect(store.updated, isEmpty);
      });
    });

    test('Discard during the first save deletes what it wrote', () {
      store.writeTime = const Duration(milliseconds: 200);
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.elapse(const Duration(milliseconds: 100));
        editor.discard();
        async.elapse(const Duration(seconds: 1));
        expect(store.inserted, hasLength(1));
        expect(store.deleted, [42]);
      });
    });

    test('an error in a save marks it failed; the next save still runs', () {
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
      store.failWith = StateError('a bug');
      run(args(withBeep), (async, editor, state) {
        editor.flush();
        async.flushMicrotasks();
        expect(state().saveStatus, SaveStatus.failed);
        store.failWith = null;
        editor.flush();
        async.flushMicrotasks();
        expect(store.inserted, hasLength(1));
        expect(state().saveStatus, SaveStatus.saved);
      });
      expect(reported.single.exception, isA<StateError>());
    });

    test('an undo past Set START after a save keeps the saved string', () {
      run(args(noBeep), (async, editor, state) {
        editor.setStart(1000);
        editor.flush();
        async.flushMicrotasks();
        final saved = store.inserted.single;
        expect(saved.shots, isNotEmpty);
        editor.undo();
        expect(state().doc.startMs, isNull);
        async.elapse(const Duration(seconds: 1));
        editor.flush();
        async.flushMicrotasks();
        expect(store.updated, isEmpty);
        expect(state().saveStatus, SaveStatus.unsaved);
        editor.setStart(1100);
        async.elapse(const Duration(seconds: 1));
        expect(store.updated.single.videoStartMs, 1100);
      });
    });

    test('closing the editor deletes the clip\'s folder', () {
      run(args(withBeep), (async, editor, state) {});
      expect(session.disposed, isTrue);
    });
  });

  group('editing', () {
    test('deleting a shot can be undone', () {
      run(args(withBeep), (async, editor, state) {
        final id = state().doc.activeShots[1].id;
        editor.select(id);
        editor.deleteShot(id);
        expect(state().doc.activeShots, hasLength(4));
        expect(state().selectedId, isNull);
        expect(state().canUndo, isTrue);
        editor.undo();
        expect(state().doc.activeShots, hasLength(5));
        expect(state().canUndo, isFalse);
      });
    });

    test('a held nudge or a drag is one undo step', () {
      run(args(withBeep), (async, editor, state) {
        final shot = state().doc.activeShots[2];
        editor.beginGesture();
        editor.endGesture();
        expect(state().canUndo, isFalse, reason: 'nothing changed');
        editor.beginGesture();
        for (var i = 0; i < 12; i++) {
          editor.nudge(shot.id, 1);
        }
        editor.endGesture();
        editor.beginGesture();
        editor.moveShot(shot.id, shot.ms + 40);
        editor.moveShot(shot.id, shot.ms + 55);
        editor.endGesture();
        expect(state().doc.shotById(shot.id)!.ms, shot.ms + 55);
        editor.undo();
        expect(state().doc.shotById(shot.id)!.ms, shot.ms + 12);
        editor.undo();
        expect(state().doc.shotById(shot.id)!.ms, shot.ms);
        expect(state().canUndo, isFalse);
      });
    });

    test('a shot let go where it was (a pinch) is no edit', () {
      run(args(withBeep), (async, editor, state) {
        final shot = state().doc.activeShots[2];
        editor.flush();
        async.flushMicrotasks();
        editor.select(shot.id);
        editor.beginGesture();
        editor.moveShot(shot.id, shot.ms);
        editor.endGesture();
        expect(state().doc.shotById(shot.id)!.origin, ShotOrigin.detected);
        expect(state().canUndo, isFalse);
        expect(state().saveStatus, SaveStatus.saved);
      });
    });

    test('an added shot is selected and nudges by a millisecond', () {
      run(args(withBeep), (async, editor, state) {
        editor.addShot(6000);
        final id = state().selectedId!;
        editor.nudge(id, 1);
        expect(state().selected!.ms, 6001);
      });
    });

    test('+ Shot where a shot already is adds nothing', () {
      run(args(withBeep), (async, editor, state) {
        expect(editor.addShot(6000), isTrue);
        final added = state().selectedId;
        final doc = state().doc;
        // Done, then the second tap of a double tap lands on + Shot.
        editor.select(null);
        expect(editor.addShot(6000), isFalse);
        expect(state().doc, same(doc));
        expect(state().selectedId, isNull);
        // One undo takes the one shot back.
        editor.undo();
        expect(state().doc.shotById(added!), isNull);
        expect(state().canUndo, isFalse);
      });
    });

    test('a new sensitivity keeps edits, and the latest choice wins', () {
      analyzer.delays[ShotSensitivity.fewer] = const Duration(seconds: 2);
      run(args(withBeep), (async, editor, state) {
        final deleted = state().doc.activeShots.first;
        editor.deleteShot(deleted.id);
        editor.addShot(6000);
        editor.setSensitivity(ShotSensitivity.fewer);
        editor.setSensitivity(ShotSensitivity.more);
        async.elapse(const Duration(seconds: 3));
        expect(state().sensitivity, ShotSensitivity.more);
        expect(state().sensitivityBusy, isFalse);
        final times = [for (final s in state().doc.activeShots) s.ms];
        expect(times, isNot(contains(deleted.ms)));
        expect(times, contains(6000));
      });
    });

    test('undo takes the level back with the markers', () {
      run(args(withBeep), (async, editor, state) {
        final before = [for (final s in state().doc.activeShots) s.ms];
        editor.setSensitivity(ShotSensitivity.more);
        async.elapse(const Duration(seconds: 1));
        expect(state().sensitivity, ShotSensitivity.more);
        editor.undo();
        expect(state().sensitivity, ShotSensitivity.normal);
        expect([for (final s in state().doc.activeShots) s.ms], before);
      });
    });

    test('a failed detection keeps the level, and choosing it again retries',
        () {
      run(args(withBeep), (async, editor, state) {
        analyzer.failNext = Exception('isolate died');
        editor.setSensitivity(ShotSensitivity.more);
        expect(state().sensitivity, ShotSensitivity.more);
        expect(state().sensitivityBusy, isTrue);
        async.elapse(const Duration(seconds: 1));
        expect(state().sensitivity, ShotSensitivity.normal);
        expect(state().sensitivityBusy, isFalse);
        expect(state().canUndo, isFalse);
        editor.setSensitivity(ShotSensitivity.more);
        async.elapse(const Duration(seconds: 1));
        expect(state().sensitivity, ShotSensitivity.more);
        expect(state().canUndo, isTrue);
      });
    });

    test('an error in a detection is reported and stops the spinner', () {
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
      run(args(withBeep), (async, editor, state) {
        analyzer.failNext = StateError('a bug');
        editor.setSensitivity(ShotSensitivity.fewer);
        async.elapse(const Duration(seconds: 1));
        expect(state().sensitivityBusy, isFalse);
        expect(state().sensitivity, ShotSensitivity.normal);
      });
      expect(reported.single.exception, isA<StateError>());
    });

    test('choosing the markers\' own level again stops a running one', () {
      analyzer.delays[ShotSensitivity.more] = const Duration(seconds: 2);
      run(args(withBeep), (async, editor, state) {
        editor.setSensitivity(ShotSensitivity.more);
        editor.setSensitivity(ShotSensitivity.normal);
        expect(state().sensitivityBusy, isFalse);
        async.elapse(const Duration(seconds: 3));
        expect(state().sensitivity, ShotSensitivity.normal);
        expect(state().canUndo, isFalse);
      });
    });

    test('a new sensitivity drops a selection whose shot it replaced', () {
      run(args(withBeep), (async, editor, state) {
        editor.select(state().doc.activeShots[1].id);
        editor.setSensitivity(ShotSensitivity.more);
        async.elapse(const Duration(seconds: 1));
        expect(state().selectedId, isNull);
      });
    });

    test('a new sensitivity that lands after the editor closed changes nothing',
        () {
      analyzer.delays[ShotSensitivity.more] = const Duration(seconds: 1);
      fakeAsync((async) {
        final container = ProviderContainer(overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          videoStringStoreProvider.overrideWithValue(store),
          clipAnalyzerProvider.overrideWithValue(analyzer),
        ]);
        final a = args(withBeep);
        final sub = container.listen(clipEditorProvider(a), (_, __) {});
        final editor = container.read(clipEditorProvider(a).notifier);
        editor.flush();
        async.flushMicrotasks();
        editor.setSensitivity(ShotSensitivity.more);
        async.elapse(const Duration(milliseconds: 100));
        // The user left: the editor saved and closed.
        sub.close();
        container.dispose();
        async.elapse(const Duration(seconds: 3));
        expect(store.inserted, hasLength(1));
        expect(store.updated, isEmpty);
      });
    });
  });

  test('a reopened string shows its saved markers and updates it', () {
    final saved = TimerString(
      id: 7,
      createdAt: DateTime(2026, 10, 21),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [Shot(index: 0, timeMs: 1500, manual: true)],
      label: 'Bill drill',
      notes: 'slow draw',
      penaltyMs: 2000,
      source: StringSource.video,
      videoStartMs: 1000,
    );
    run(args(withBeep, saved: saved), (async, editor, state) {
      expect(state().reopened, isTrue);
      expect([for (final s in state().doc.activeShots) s.ms], [2500]);
      editor.setSensitivity(ShotSensitivity.more);
      async.elapse(const Duration(seconds: 1));
      expect(state().doc.activeShots, hasLength(1));
      editor.flush();
      async.flushMicrotasks();
      expect(store.updated, isEmpty, reason: 'nothing changed');
      editor.addShot(3000);
      editor.flush();
      async.flushMicrotasks();
      expect(store.inserted, isEmpty);
      final s = store.updated.single;
      expect(s.id, 7);
      // Set in Review: the editor saves them as they were.
      expect(s.label, 'Bill drill');
      expect(s.notes, 'slow draw');
      expect(s.penaltyMs, 2000);
      expect(s.videoStartMs, 1000);
      expect(s.shots.map((x) => x.timeMs), [1500, 2000]);
      expect(s.shots.map((x) => x.manual), [true, true]);
    });
  });
}
