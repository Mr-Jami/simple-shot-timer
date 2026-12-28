// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/playlist_session.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';

import 'timer_harness.dart';

/// Plays whole playlists through `PlaylistPlayer` and the real timer, with
/// fakes behind the timer's ports, under FakeAsync.

DrillConfig _config(AppSettings s) => DrillConfig.fromSettings(s);

/// Three drills with an instant start, so a run begins on START. Their last
/// beeps come 2 s, 3 s and 4 s after the start beep.
final _a = _config(const AppSettings(
  delayMode: DelayMode.instant,
  drillMode: DrillMode.par,
  parDurationMs: 2000,
));
final _b = _config(const AppSettings(
  delayMode: DelayMode.instant,
  drillMode: DrillMode.stage,
  stageDurationMs: 3000,
));
final _c = _config(const AppSettings(
  delayMode: DelayMode.instant,
  drillMode: DrillMode.par,
  parDurationMs: 2000,
  parRepeatCount: 2,
  parIntervalMs: 0,
));
final _standard = _config(const AppSettings(delayMode: DelayMode.instant));

const _tail = Duration(milliseconds: TimerNotifier.endTailMs);
const _aEnds = Duration(seconds: 2);
const _bEnds = Duration(seconds: 3);
const _cEnds = Duration(seconds: 4);
const _moment = Duration(milliseconds: 20);

class _Player extends TimerHarness {
  _Player(super.prefs);

  PlaylistPlayer get player => container.read(playlistPlayerProvider.notifier);
  PlaylistSession? get session => container.read(playlistPlayerProvider);
  DrillConfig get loaded =>
      DrillConfig.fromSettings(container.read(settingsProvider));
  DrillPlaylist get playlist => container.read(drillPlaylistsProvider).single;

  /// The saved drill that is shown as selected.
  String? get active => container.read(activeDrillProvider)?.name;

  /// A tap on the saved drill [name].
  void apply(String name, FakeAsync async) {
    container.read(settingsProvider.notifier).applyDrill(container
        .read(customDrillsProvider)
        .singleWhere((d) => d.name == name));
    async.flushMicrotasks();
  }

  /// Saves A, B and C (and a Standard drill), and a playlist of [drillIds].
  void seed(
    FakeAsync async, {
    List<int> drillIds = const [1, 2, 3],
    bool autoPlay = true,
    int breakSeconds = 10,
  }) {
    final drills = container.read(customDrillsProvider.notifier);
    final playlists = container.read(drillPlaylistsProvider.notifier);
    drills
      ..add('A', _a)
      ..add('B', _b)
      ..add('C', _c)
      ..add('Standard', _standard);
    async.flushMicrotasks();
    playlists.add('Routine');
    async.flushMicrotasks();
    for (final id in drillIds) {
      playlists.addDrill(1, id);
    }
    playlists
      ..setAutoPlay(1, autoPlay)
      ..setBreakSeconds(1, breakSeconds);
    async.flushMicrotasks();
    // Listening, as the Timer tab does.
    container.listen(playlistPlayerProvider, (_, __) {});
    // And watching the playlist, as its page does while it is open. Every
    // edit of a playlist is made there, and a derived provider that is
    // watched answers a read from what it held before the edit.
    container.listen(drillPlaylistProvider(1), (_, __) {});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('starting a playlist', () {
    test('loads its first drill and waits for START', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        expect(h.player.play(h.playlist), isTrue);

        final s = h.session!;
        expect(s.name, 'Routine');
        expect(s.steps.map((step) => step.name), ['A', 'B', 'C']);
        expect(s.index, 0);
        expect(s.stepDone, isFalse);
        expect(h.loaded, _a);
        expect(h.phase, TimerPhase.idle);
      });
    });

    test(
        'its drill is the active one, also among drills with the same values '
        '(#112)', () {
      fakeAsync((async) {
        final h = _Player(prefs)
          ..seed(async, drillIds: [5, 6], autoPlay: false);
        h.container.read(customDrillsProvider.notifier)
          ..add('A too', _a)
          ..add('A three', _a);
        async.flushMicrotasks();
        h.apply('A', async);

        h.player.play(h.playlist);
        expect(h.session!.current.name, 'A too');
        expect(h.active, 'A too');
        h.press(h.player.start, async);
        h.stopRun(async);
        h.press(h.player.startNext, async);
        expect(h.session!.current.name, 'A three');
        expect(h.active, 'A three');

        // It stays loaded, so it stays the active one.
        h.stopRun(async);
        h.player.end();
        async.flushMicrotasks();
        expect(h.active, 'A three');
      });
    });

    test('leaves out drills that have no last beep', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, drillIds: [4, 2, 4, 1]);
        h.player.play(h.playlist);
        expect(h.session!.steps.map((step) => step.name), ['B', 'A']);
        expect(h.loaded, _b);
      });
    });

    test('does nothing for a playlist with nothing to play', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, drillIds: [4]);
        expect(h.player.play(h.playlist), isFalse);
        expect(h.session, isNull);
      });
    });

    test('takes the result of the run before off the screen (#160)', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.apply('A', async);
        h.startRun(async);
        h.source.fire(700);
        async.flushMicrotasks();
        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);
        h.player.play(h.playlist);
        expect(h.phase, TimerPhase.idle);
        expect(h.store.strings, hasLength(1));
      });
    });

    test('each PLAY counts, also on the playlist already playing', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        final first = h.session!.playId;
        h.player.play(h.playlist);
        expect(h.session!.playId, isNot(first));
      });
    });
  });

  group('a tap on a mark (#160)', () {
    test('goes ahead and back, and the drill waits for START', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.player.goTo(2);
        async.flushMicrotasks();
        expect(h.session!.index, 2);
        expect(h.session!.stepDone, isFalse);
        expect(h.loaded, _c);
        expect(h.active, 'C');
        async.elapse(const Duration(minutes: 1));
        expect(h.phase, TimerPhase.idle);

        // Only what was run counts as done, not what was jumped over.
        h.press(h.player.start, async);
        h.stopRun(async);
        expect(h.session!.ran, {2});
        expect(h.session!.complete, isTrue);

        h.player.goTo(0);
        async.flushMicrotasks();
        expect(h.loaded, _a);
        expect(h.session!.complete, isFalse);
        h.press(h.player.start, async);
        h.stopRun(async);
        expect(h.session!.ran, {0, 2});
        // NEXT goes on in the order of the playlist from there.
        h.press(h.player.startNext, async);
        expect(h.session!.index, 1);
        h.stopRun(async);
        expect(h.session!.ran, {0, 1, 2});
      });
    });

    test('the drill just run can be tapped to get ready for it again', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        final waiting = h.session;
        h.player.goTo(0);
        expect(h.session, same(waiting), reason: 'it waits for START already');

        h.press(h.player.start, async);
        h.stopRun(async);
        h.player.goTo(0);
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.idle);
        expect(h.session!.stepDone, isFalse);
        expect(h.session!.ran, {0});
      });
    });

    test('ends a break and lets go of everything held for it', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        for (var s = 0; s < 60 && !h.session!.onBreak; s++) {
          async.elapse(const Duration(seconds: 1));
        }
        expect(h.session!.onBreak, isTrue);
        expect(h.env.foreground, isTrue);
        h.player.goTo(2);
        async.flushMicrotasks();
        expect(h.session!.onBreak, isFalse);
        expect(h.session!.index, 2);
        async.elapse(const Duration(minutes: 5));
        expect(h.phase, TimerPhase.idle, reason: 'START starts it');
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);

        // Auto-play goes on from there.
        h.press(h.player.start, async);
        async.elapse(const Duration(minutes: 1));
        expect(h.session!.complete, isTrue);
      });
    });

    test('does nothing during a string or while one is being started', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.goTo(1);
        expect(h.session, isNull, reason: 'no playlist');
        h.player.play(h.playlist);
        h.source.permissionDelay = const Duration(milliseconds: 100);
        h.player.start();
        h.player.goTo(2);
        expect(h.session!.index, 0);
        async.elapse(const Duration(milliseconds: 300));
        expect(h.phase, TimerPhase.running);
        h.player.goTo(2);
        expect(h.session!.index, 0);
        expect(h.phase, TimerPhase.running);
        h.stopRun(async);
        h.player.goTo(3);
        h.player.goTo(-1);
        expect(h.session!.index, 0);
      });
    });

    test('leaves a result alone that could not be saved', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.source.fire(700);
        async.flushMicrotasks();
        h.store.failInserts = true;
        h.stopRun(async);
        h.player.goTo(1);
        async.flushMicrotasks();
        expect(h.session!.index, 1);
        expect(h.state.unsaved, isTrue);
      });
    });

    test('START OVER begins with no drill done', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.player.goTo(2);
        h.press(h.player.start, async);
        h.stopRun(async);
        h.press(h.player.startOver, async);
        expect(h.session!.ran, isEmpty);
        expect(h.session!.index, 0);
      });
    });
  });

  group('without auto-play', () {
    test('a drill runs on past its last beep until STOP', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        expect(h.phase, TimerPhase.running);

        async.elapse(const Duration(minutes: 2));
        expect(h.phase, TimerPhase.running);
        expect(h.session!.stepDone, isFalse);

        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);
        expect(h.session!.stepDone, isTrue);
        expect(h.session!.onBreak, isFalse);
        async.elapse(const Duration(minutes: 2));
        expect(h.phase, TimerPhase.finished,
            reason: 'nothing starts by itself');
        expect(h.session!.index, 0);
      });
    });

    test('NEXT loads the next drill and runs it', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);

        h.press(h.player.startNext, async);
        expect(h.session!.index, 1);
        expect(h.session!.stepDone, isFalse);
        expect(h.loaded, _b);
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 2);
      });
    });

    test('Repeat runs the same drill once more and stays in place', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);

        h.press(h.player.start, async);
        expect(h.session!.index, 0);
        expect(h.loaded, _a);
        expect(h.phase, TimerPhase.running);
        expect(h.session!.stepDone, isTrue, reason: 'moving on stays possible');
      });
    });

    test(
        'after the last drill the playlist is complete, and START OVER runs '
        'the first one', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);
        h.press(h.player.startNext, async);
        h.stopRun(async);
        h.press(h.player.startNext, async);
        expect(h.session!.isLast, isTrue);
        expect(h.session!.complete, isFalse);
        h.stopRun(async);
        expect(h.session!.complete, isTrue);

        h.press(h.player.startNext, async);
        expect(h.phase, TimerPhase.finished, reason: 'there is no next drill');

        h.press(h.player.startOver, async);
        expect(h.session!.index, 0);
        expect(h.session!.stepDone, isFalse);
        expect(h.loaded, _a);
        expect(h.phase, TimerPhase.running);
      });
    });

    test('STOP before the start beep does not count as a run', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        // Drill A with a start delay, so there is a countdown to stop in.
        h.container.read(customDrillsProvider.notifier).edit(
              1,
              name: 'A',
              config: _config(const AppSettings(
                delayMode: DelayMode.fixed,
                fixedDelayMs: 3000,
                drillMode: DrillMode.par,
              )),
            );
        async.flushMicrotasks();
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        expect(h.phase, TimerPhase.countdown);

        h.stopRun(async);
        expect(h.phase, TimerPhase.idle);
        expect(h.session!.stepDone, isFalse);
      });
    });
  });

  group('with auto-play', () {
    test(
        'plays the whole playlist: each drill ends after its last beep, the '
        'break counts down, the next drill starts', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, breakSeconds: 10);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        expect(h.phase, TimerPhase.running);

        // Drill A ends by itself and the break begins.
        async.elapse(_aEnds + _tail);
        expect(h.phase, TimerPhase.finished);
        expect(h.session!.index, 0);
        expect(h.session!.stepDone, isTrue);
        expect(h.session!.breakRemaining, 10);

        async.elapse(const Duration(seconds: 3));
        expect(h.session!.breakRemaining, 7);
        expect(h.source.startCalls, 1);

        // The break is over: B is loaded and runs.
        async.elapse(const Duration(seconds: 7) + _moment);
        expect(h.session!.index, 1);
        expect(h.session!.onBreak, isFalse);
        expect(h.loaded, _b);
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 2);

        // B ends, break, C runs.
        async.elapse(_bEnds + _tail);
        expect(h.session!.breakRemaining, 10);
        async.elapse(const Duration(seconds: 10) + _moment);
        expect(h.session!.index, 2);
        expect(h.loaded, _c);
        expect(h.phase, TimerPhase.running);

        // C is the last one: it ends, and nothing follows.
        async.elapse(_cEnds + _tail);
        expect(h.phase, TimerPhase.finished);
        expect(h.session!.complete, isTrue);
        expect(h.session!.onBreak, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 3);
        expect(h.phase, TimerPhase.finished);
      });
    });

    test(
        'the wake lock and the service are held through the breaks and let '
        'go after the last drill', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, drillIds: [1, 2]);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail);
        expect(h.session!.onBreak, isTrue);
        expect(h.env.foreground, isTrue);
        expect(h.env.awake, isTrue);

        async.elapse(const Duration(seconds: 10) + _moment);
        expect(h.phase, TimerPhase.running);
        expect(h.env.foreground, isTrue);

        async.elapse(_bEnds + _tail);
        expect(h.session!.complete, isTrue);
        expect(h.env.foreground, isFalse);
        expect(h.env.awake, isFalse);
      });
    });

    test('a break of zero seconds starts the next drill right away', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, breakSeconds: 0);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + _moment);
        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 2);
      });
    });

    test(
        'STOP during a drill pauses auto-play, and the playlist keeps its '
        'place', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(const Duration(seconds: 1));
        h.stopRun(async);

        expect(h.phase, TimerPhase.finished);
        expect(h.session!.index, 0);
        expect(h.session!.stepDone, isTrue);
        expect(h.session!.onBreak, isFalse);
        expect(h.env.foreground, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 1, reason: 'nothing starts by itself');
      });
    });

    test('NEXT after a STOP goes on, and auto-play takes over again', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);

        h.press(h.player.startNext, async);
        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.running);

        async.elapse(_bEnds + _tail);
        expect(h.session!.breakRemaining, 10);
        async.elapse(const Duration(seconds: 10) + _moment);
        expect(h.session!.index, 2);
        expect(h.phase, TimerPhase.running);
      });
    });

    test('Repeat after a STOP reruns the drill, then auto-play moves on', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);

        h.press(h.player.start, async);
        expect(h.session!.index, 0);
        async.elapse(_aEnds + _tail);
        expect(h.session!.onBreak, isTrue);
        async.elapse(const Duration(seconds: 10) + _moment);
        expect(h.session!.index, 1);
      });
    });

    test('NEXT during a break skips the rest of it', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, breakSeconds: 60);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + const Duration(seconds: 5));
        expect(h.session!.breakRemaining, 55);

        h.press(h.player.startNext, async);
        expect(h.session!.index, 1);
        expect(h.session!.onBreak, isFalse);
        expect(h.phase, TimerPhase.running);
        expect(h.env.foreground, isTrue);
        expect(h.env.foregroundStarts, 1,
            reason: 'the service was running and is not asked for again');

        // The skipped break does not come back to start a drill.
        async.elapse(const Duration(seconds: 2));
        expect(h.session!.index, 1);
        expect(h.source.startCalls, 2);
      });
    });

    test('STOP during a break keeps the next drill from starting', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + const Duration(seconds: 4));
        expect(h.session!.breakRemaining, 6);

        h.player.stopBreak();
        async.flushMicrotasks();
        expect(h.session!.onBreak, isFalse);
        expect(h.session!.index, 0);
        expect(h.session!.stepDone, isTrue);
        expect(h.env.foreground, isFalse);
        expect(h.env.awake, isFalse);

        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 1);
        expect(h.phase, TimerPhase.finished);
      });
    });

    for (final seconds in [10, 0]) {
      test(
          'a string that could not be saved holds the playlist where it is '
          '($seconds s break)', () {
        fakeAsync((async) {
          final h = _Player(prefs)..seed(async, breakSeconds: seconds);
          h.player.play(h.playlist);
          h.press(h.player.start, async);
          h.source.fire(800);
          h.store.failInserts = true;
          async.elapse(_aEnds + _tail + _moment);

          // The result stays on screen: no break, and nothing held for one.
          expect(h.phase, TimerPhase.finished);
          expect(h.state.saveFailure, SaveFailure.other);
          expect(h.session!.index, 0);
          expect(h.session!.stepDone, isTrue);
          expect(h.session!.onBreak, isFalse);
          expect(h.env.foreground, isFalse);
          expect(h.env.awake, isFalse);
          async.elapse(const Duration(minutes: 5));
          expect(h.source.startCalls, 1,
              reason: 'the next start would drop the string');

          // So the string can still be saved.
          h.store.failInserts = false;
          h.press(h.timer.saveAgain, async);
          expect(h.store.strings.single.label, 'Routine · A');
          expect(h.store.strings.single.shots, hasLength(1));
          // And the playlist still waits for NEXT.
          async.elapse(const Duration(minutes: 5));
          expect(h.source.startCalls, 1);
          expect(h.session!.index, 0);
        });
      });
    }
  });

  group('a next drill that cannot start', () {
    test('the next drill takes the service over without asking for it again',
        () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        expect(h.env.foregroundStarts, 1);
        async.elapse(_aEnds + _tail + const Duration(seconds: 10) + _moment);

        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.running);
        expect(h.env.foreground, isTrue);
        expect(h.env.foregroundStarts, 1,
            reason: 'asking again can bring up a permission prompt');
      });
    });

    test('a wake lock that will not come on again does not hold it up', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);

        h.env.failAwakeOn = true;
        async.elapse(_aEnds + _tail + const Duration(seconds: 10) + _moment);

        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.running);
        expect(h.state.error, isNull);
        expect(h.env.foreground, isTrue);
        h.stopRun(async);
      });
    });

    for (final seconds in [10, 0]) {
      test(
          'after a $seconds s break the playlist waits at that drill, says '
          'so and holds nothing', () {
        fakeAsync((async) {
          final h = _Player(prefs)..seed(async, breakSeconds: seconds);
          h.player.play(h.playlist);
          h.press(h.player.start, async);
          expect(h.env.foreground, isTrue);
          expect(h.env.awake, isTrue);

          // The mic will not come on for the drill after the break.
          h.source.failStart = true;
          async.elapse(_aEnds + _tail + Duration(seconds: seconds) + _moment);

          expect(h.session!.index, 1);
          expect(h.session!.stepDone, isFalse);
          expect(h.session!.onBreak, isFalse);
          expect(h.session!.launching, isFalse);
          expect(h.phase, TimerPhase.idle);
          expect(h.state.error, 'errors.micStartFailed');
          expect(h.env.foreground, isFalse);
          expect(h.env.awake, isFalse);
          async.elapse(const Duration(minutes: 5));
          expect(h.source.startCalls, 2, reason: 'nothing follows by itself');

          // START runs the drill the playlist is waiting at.
          h.source.failStart = false;
          h.press(h.player.start, async);
          expect(h.phase, TimerPhase.running);
          expect(h.session!.index, 1);
          expect(h.loaded, _b);
          expect(h.env.foreground, isTrue);
          h.stopRun(async);
        });
      });
    }

    test(
        'an error the timer has no answer to is passed on, and still '
        'nothing stays held', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, breakSeconds: 60);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + _moment);
        expect(h.session!.onBreak, isTrue);
        expect(h.env.foreground, isTrue);
        expect(h.env.awake, isTrue);

        h.source.failPermission = true;
        Object? passedOn;
        h.player.startNext().catchError((Object e) {
          passedOn = e;
        });
        async.flushMicrotasks();

        expect(passedOn, isStateError);
        expect(h.env.foreground, isFalse);
        expect(h.env.awake, isFalse);
        expect(h.session!.launching, isFalse);
        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.finished);

        // The playlist is still there to be played on.
        h.source.failPermission = false;
        h.press(h.player.start, async);
        expect(h.phase, TimerPhase.running);
        h.stopRun(async);
      });
    });
  });

  group('while the next drill is being started', () {
    /// Auto-play up to the end of the first break, with a permission check
    /// that takes its time: the next drill is on its way, and the timer
    /// does not show it yet. (The service is no wait here. It is still
    /// running from the drill before.)
    _Player starting(FakeAsync async) {
      final h = _Player(prefs)..seed(async, breakSeconds: 5);
      h.player.play(h.playlist);
      h.press(h.player.start, async);
      async.elapse(_aEnds + _tail + const Duration(milliseconds: 4950));
      h.source.permissionDelay = const Duration(milliseconds: 300);
      async.elapse(const Duration(milliseconds: 100));
      expect(h.session!.index, 1);
      expect(h.phase, TimerPhase.finished);
      return h;
    }

    test('the session says so until the timer shows the string', () {
      fakeAsync((async) {
        final h = starting(async);
        expect(h.session!.launching, isTrue);

        async.elapse(const Duration(milliseconds: 400));
        expect(h.phase, TimerPhase.running);
        expect(h.session!.launching, isFalse);
      });
    });

    test('ending the playlist calls the start off', () {
      fakeAsync((async) {
        final h = starting(async);
        h.player.end();
        async.elapse(const Duration(milliseconds: 400));

        expect(h.session, isNull);
        expect(h.phase, TimerPhase.finished, reason: 'the last result stays');
        expect(h.source.startCalls, 1, reason: 'the mic was not started');
        expect(h.env.foreground, isFalse);
        expect(h.env.awake, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.state.inProgress, isFalse);
        expect(h.source.startCalls, 1);

        // The timer takes a plain START again.
        h.source.permissionDelay = Duration.zero;
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        h.stopRun(async);
      });
    });
  });

  group('taps that come too close together', () {
    test('NEXT twice moves on once', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);

        // The foreground service takes its time to start, and until it has
        // the button is still there to be tapped again.
        h.env.foregroundDelay = const Duration(milliseconds: 300);
        h.player.startNext();
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.finished);
        h.player.startNext();
        async.elapse(const Duration(milliseconds: 400));

        expect(h.session!.index, 1);
        expect(h.loaded, _b);
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 2);
        h.source.fire(500);
        async.flushMicrotasks();
        h.stopRun(async);
        expect(h.store.strings.single.label, 'Routine · B');
      });
    });

    test('NEXT tapped as the break runs out starts one drill, the next', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, breakSeconds: 5);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + const Duration(milliseconds: 4950));
        expect(h.session!.breakRemaining, 1);

        // The break ends and starts the next drill; that start is still
        // under way when the user taps the button that is still there.
        h.source.permissionDelay = const Duration(milliseconds: 300);
        async.elapse(const Duration(milliseconds: 100));
        expect(h.session!.index, 1);
        expect(h.phase, TimerPhase.finished);
        h.player.startNext();
        async.elapse(const Duration(milliseconds: 400));

        expect(h.session!.index, 1);
        expect(h.loaded, _b);
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 2);
      });
    });

    test('STOP while a drill is ending by itself still pauses auto-play', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.source.fire(800);
        h.store.insertDelay = const Duration(milliseconds: 200);
        // The run has begun to end and is saving its string.
        async.elapse(_aEnds + _tail);
        expect(h.phase, TimerPhase.running);

        h.timer.stop();
        async.elapse(const Duration(milliseconds: 300));
        expect(h.phase, TimerPhase.finished);
        expect(h.session!.stepDone, isTrue);
        expect(h.session!.onBreak, isFalse);
        expect(h.env.foreground, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 1);
      });
    });
  });

  group('the place in the playlist', () {
    test('survives the result that goes, as with its string deleted', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.stopRun(async);
        h.press(h.player.startNext, async);
        h.stopRun(async);

        h.timer.resetIfFinished();
        expect(h.phase, TimerPhase.idle);
        expect(h.session!.index, 1);
        expect(h.session!.stepDone, isTrue);

        h.press(h.player.startNext, async);
        expect(h.session!.index, 2);
        expect(h.phase, TimerPhase.running);
      });
    });

    test('names the saved string after the playlist and the drill', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async, autoPlay: false);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        h.source.fire(700);
        async.flushMicrotasks();
        h.stopRun(async);
        expect(h.store.strings.single.label, 'Routine · A');
      });
    });
  });

  group('a playlist stops playing', () {
    _Player playing(FakeAsync async) {
      final h = _Player(prefs)..seed(async, autoPlay: false);
      h.player.play(h.playlist);
      return h;
    }

    test('when the user ends it; the drill stays loaded', () {
      fakeAsync((async) {
        final h = playing(async);
        h.player.end();
        expect(h.session, isNull);
        expect(h.loaded, _a);
      });
    });

    test('when another drill is loaded', () {
      fakeAsync((async) {
        final h = playing(async);
        h.apply('C', async);
        expect(h.session, isNull);
      });
    });

    test('also when that drill has the same values (#112)', () {
      fakeAsync((async) {
        final h = playing(async);
        h.container.read(customDrillsProvider.notifier).add('A too', _a);
        async.flushMicrotasks();
        expect(h.session, isNotNull);
        h.apply('A too', async);
        expect(h.session, isNull);
        expect(h.active, 'A too');
      });
    });

    test('but not when its own drill is loaded once more', () {
      fakeAsync((async) {
        final h = playing(async);
        h.apply('A', async);
        expect(h.session, isNotNull);
      });
    });

    test('when two of its drills with the same values change places (#112)',
        () {
      fakeAsync((async) {
        final h = _Player(prefs);
        h.container.read(customDrillsProvider.notifier)
          ..add('A', _a)
          ..add('A too', _a);
        async.flushMicrotasks();
        final playlists = h.container.read(drillPlaylistsProvider.notifier)
          ..add('Routine');
        async.flushMicrotasks();
        playlists
          ..addDrill(1, 1)
          ..addDrill(1, 2);
        h.container.listen(playlistPlayerProvider, (_, __) {});
        h.player.play(h.playlist);
        expect(h.session!.current.name, 'A');
        playlists.moveDrill(1, 0, 1);
        async.flushMicrotasks();
        expect(h.session, isNull);
        expect(h.active, 'A');
      });
    });

    test('when a drill setting is changed', () {
      fakeAsync((async) {
        final h = playing(async);
        h.settings((s) => s.copyWith(sensitivityPercent: 77), async);
        expect(h.session, isNull);
      });
    });

    test('but not for a setting that is no part of a drill', () {
      fakeAsync((async) {
        final h = playing(async);
        h.settings(
            (s) => s.copyWith(beepVolume: 0.3, hapticOnBeep: true), async);
        expect(h.session, isNotNull);
      });
    });

    final changes = <String, void Function(_Player)>{
      'one of its drills is taken out': (h) =>
          h.container.read(drillPlaylistsProvider.notifier).removeDrillAt(1, 2),
      'its drills change places': (h) =>
          h.container.read(drillPlaylistsProvider.notifier).moveDrill(1, 1, 2),
      'one of its drills is deleted': (h) =>
          h.container.read(customDrillsProvider.notifier).delete(3),
      'one of its drills is edited into another drill': (h) => h.container
          .read(customDrillsProvider.notifier)
          .edit(2, name: 'B', config: _c),
      'it is deleted': (h) =>
          h.container.read(drillPlaylistsProvider.notifier).delete(1),
    };
    for (final MapEntry(key: what, value: change) in changes.entries) {
      test('when $what', () {
        fakeAsync((async) {
          final h = playing(async);
          change(h);
          async.flushMicrotasks();
          expect(h.session, isNull);
        });
      });
    }

    test('but takes over a new name, break or auto-play setting', () {
      fakeAsync((async) {
        final h = playing(async);
        final playlists = h.container.read(drillPlaylistsProvider.notifier);
        h.container
            .read(customDrillsProvider.notifier)
            .edit(2, name: 'Bravo', config: _b);
        async.flushMicrotasks();
        expect(h.session!.steps[1].name, 'Bravo');

        // Each one right away, not with the edit after it.
        playlists.rename(1, 'Evening');
        async.flushMicrotasks();
        expect(h.session!.name, 'Evening');
        playlists.setBreakSeconds(1, 25);
        async.flushMicrotasks();
        expect(h.session!.breakSeconds, 25);
        playlists.setAutoPlay(1, true);
        async.flushMicrotasks();
        expect(h.session!.autoPlay, isTrue);
        expect(h.session!.index, 0);
      });
    });

    test(
        'and plays on when its notes change, or the lists it is in are put '
        'in another order (#108)', () {
      fakeAsync((async) {
        final h = playing(async);
        final playlists = h.container.read(drillPlaylistsProvider.notifier);
        final drills = h.container.read(customDrillsProvider.notifier);

        playlists.setNotes(1, 'Two targets at 7 m.');
        async.flushMicrotasks();
        expect(h.session, isNotNull);

        playlists.add('Other');
        async.flushMicrotasks();
        playlists.move(0, 1);
        async.flushMicrotasks();
        expect(
          h.container.read(drillPlaylistsProvider).map((p) => p.name),
          ['Other', 'Routine'],
        );
        expect(h.session, isNotNull);

        drills.move(0, 3);
        async.flushMicrotasks();
        expect(
          h.container.read(customDrillsProvider).map((d) => d.name),
          ['B', 'C', 'Standard', 'A'],
        );
        expect(h.session, isNotNull);
        expect(h.session!.index, 0);
        expect(h.session!.steps.map((s) => s.name), ['A', 'B', 'C']);
        expect(h.loaded, _a);
      });
    });

    test('auto-play switched off during a break calls the break off', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + const Duration(seconds: 2));
        expect(h.session!.onBreak, isTrue);

        h.container.read(drillPlaylistsProvider.notifier).setAutoPlay(1, false);
        async.flushMicrotasks();
        expect(h.session!.onBreak, isFalse);
        expect(h.session!.autoPlay, isFalse);
        expect(h.env.foreground, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 1);
      });
    });

    test('and an ended break lets go of the wake lock and the service', () {
      fakeAsync((async) {
        final h = _Player(prefs)..seed(async);
        h.player.play(h.playlist);
        h.press(h.player.start, async);
        async.elapse(_aEnds + _tail + const Duration(seconds: 2));
        expect(h.env.foreground, isTrue);

        h.player.end();
        async.flushMicrotasks();
        expect(h.env.foreground, isFalse);
        async.elapse(const Duration(minutes: 5));
        expect(h.source.startCalls, 1);
      });
    });
  });
}
