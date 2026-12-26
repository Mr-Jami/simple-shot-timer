// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';

import 'timer_harness.dart';

/// Issue #133: the running time on screen, through whole runs of
/// `TimerNotifier`. The arithmetic of it is in shown_time_test.dart; here it
/// is about when the timer starts, corrects and restarts it.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  // The clock of a run is a real stopwatch: fake time does not move it. So
  // these tests wait in real time, and hold what they read against ranges
  // with room for a slow machine. Fake time only makes the timers fire.
  void wait(int ms) => sleep(Duration(milliseconds: ms));

  /// The time on screen after the next 50 ms tick.
  int shownAfterTick(TimerHarness h, FakeAsync async) {
    async.elapse(const Duration(milliseconds: 50));
    return h.state.elapsedMs;
  }

  /// An instant start with [estimateMs] learned as the speaker's delay.
  AppSettings Function(AppSettings) instant(int estimateMs) =>
      (s) => s.copyWith(
            delayMode: DelayMode.instant,
            beepLatencyEstimateMs: estimateMs,
          );

  group('the time on screen', () {
    test('waits at zero until the beep is due, then counts', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant(600), async);
        h.startRun(async);

        wait(100);
        expect(shownAfterTick(h, async), 0,
            reason: 'the beep cannot be heard yet');

        wait(700);
        final shown = shownAfterTick(h, async);
        expect(shown, greaterThan(0));
        h.stopRun(async);
        // The measured time counts from the request, 600 ms earlier (and
        // STOP came a moment after the tick).
        expect(h.timer.stopTimeMs - shown, inInclusiveRange(600, 900));
      });
    });

    test(
        'keeps its value when the beep is heard later than expected, and '
        'is the measured time a moment later', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant(100), async);
        h.startRun(async);

        wait(400);
        final before = shownAfterTick(h, async);
        expect(before, greaterThanOrEqualTo(250));

        // The beep sounded 300 ms after it was asked for: t=0 moves there.
        h.source.hearBeep(300);
        async.flushMicrotasks();
        final after = shownAfterTick(h, async);
        expect(after, greaterThanOrEqualTo(before),
            reason: 'no step back by the 300 ms');
        expect(after - before, lessThan(200), reason: 'and none forward');

        // 200 ms ahead of the measured time, given up within 800 ms.
        wait(1000);
        final settled = shownAfterTick(h, async);
        h.stopRun(async);
        expect(h.timer.stopTimeMs - settled, inInclusiveRange(0, 150));
      });
    });

    test(
        'shot times are measured from the heard beep, whatever the screen '
        'shows, and the delay is learned', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant(100), async);
        h.startRun(async);

        // Until the beep is heard, a shot counts from the request (which
        // the real clock puts at 0 ms, or a few later on a slow machine).
        h.source.fire(900);
        async.flushMicrotasks();
        expect(h.state.shots.single.timeMs, inInclusiveRange(850, 900));

        h.source.hearBeep(300);
        async.flushMicrotasks();
        expect(h.state.shots.single.timeMs, 600);

        h.source.fire(1500);
        async.flushMicrotasks();
        expect([for (final s in h.state.shots) s.timeMs], [600, 1200]);

        h.stopRun(async);
        expect([for (final s in h.store.strings.single.shots) s.timeMs],
            [600, 1200]);
        // 70 % of the 100 ms it had, 30 % of the 300 ms it measured.
        expect(
          h.container.read(settingsProvider).beepLatencyEstimateMs,
          closeTo(160, 2),
        );
      });
    });

    test('makes up the wait without a jump when no beep is heard', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant(300), async);
        h.startRun(async);

        wait(400);
        final real = Stopwatch()..start();
        final before = shownAfterTick(h, async);
        // The wait for the beep ends after 900 ms, in fake time.
        async.elapse(const Duration(milliseconds: 900));
        wait(100);
        final after = shownAfterTick(h, async);
        final passedMs = real.elapsedMilliseconds;

        // A quarter faster than the clock at most. Set to the measured time
        // in one go, it would have gained the whole 300 ms here.
        expect(after - before, greaterThanOrEqualTo(90));
        expect(after - before, lessThanOrEqualTo((passedMs * 1.25).ceil() + 3));

        // 300 ms behind the measured time, made up within 1200 ms.
        wait(1300);
        final settled = shownAfterTick(h, async);
        h.stopRun(async);
        expect(h.timer.stopTimeMs - settled, inInclusiveRange(0, 150));
      });
    });

    test(
        'a beep heard at an impossible moment moves nothing, and the time '
        'makes up the wait as if none was heard', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant(200), async);
        h.startRun(async);
        h.source.fire(500);
        async.flushMicrotasks();

        wait(300);
        // 800 ms after the request: longer than any speaker takes.
        h.source.hearBeep(800);
        async.flushMicrotasks();

        // 200 ms behind the measured time, made up within 800 ms. The wait
        // for the beep has not run out by itself: that takes 900 ms of fake
        // time.
        wait(900);
        final settled = shownAfterTick(h, async);
        h.stopRun(async);
        expect(h.timer.stopTimeMs - settled, inInclusiveRange(0, 150));

        // t=0 stays at the request, and nothing is learned from it.
        expect(
          h.store.strings.single.shots.single.timeMs,
          inInclusiveRange(450, 500),
        );
        expect(h.container.read(settingsProvider).beepLatencyEstimateMs, 200);
      });
    });

    test(
        'with a Beep latency offset the time counts from the request plus '
        'the offset, with no wait on top', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(600)(s).copyWith(audioLatencyOffsetMs: 400),
          async,
        );
        h.startRun(async);

        wait(100);
        expect(shownAfterTick(h, async), 0, reason: 't=0 lies 400 ms ahead');

        wait(500);
        final shown = shownAfterTick(h, async);
        expect(shown, greaterThan(0),
            reason: 'the learned 600 ms are not waited for as well');
        h.stopRun(async);
        // It is the measured time (and STOP came a moment after the tick).
        expect(h.timer.stopTimeMs - shown, inInclusiveRange(0, 150));
      });
    });

    test('with par repeats every round waits at zero for its own beep', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(400)(s).copyWith(
            drillMode: DrillMode.par,
            parDurationMs: 1000,
            parRepeatCount: 2,
            parIntervalMs: 500,
          ),
          async,
        );
        h.startRun(async);

        wait(500);
        expect(shownAfterTick(h, async), greaterThan(0));

        // The start beep of the second round, 1.5 s into the run, and the
        // 400 ms the speaker takes.
        async.elapse(const Duration(milliseconds: 1500));
        expect(h.beeps.startBeeps, 2);
        async.elapse(const Duration(milliseconds: 400));
        expect(h.state.currentParIndex, 2);
        expect(h.state.elapsedMs, 0);

        wait(100);
        expect(shownAfterTick(h, async), 0,
            reason: 'its beep is not due yet by the clock');
        wait(450);
        expect(shownAfterTick(h, async), greaterThan(0));
      });
    });

    for (final (rest, beeps) in [(0, 'par'), (500, 'start')]) {
      test(
          'with a rest of $rest ms a round and its time stay on screen until '
          'the next $beeps beep is due, together with the flash', () {
        fakeAsync((async) {
          final h = TimerHarness(prefs);
          h.settings(
            (s) => instant(300)(s).copyWith(
              drillMode: DrillMode.par,
              parDurationMs: 1000,
              parRepeatCount: 3,
              parIntervalMs: rest,
            ),
            async,
          );
          h.press(h.timer.start, async);
          wait(400);
          expect(shownAfterTick(h, async), greaterThan(0));

          // 60 ms of the run have passed: START, and the tick above.
          async.elapse(Duration(milliseconds: 1000 + rest - 60 + 10));
          expect(h.beeps.startBeeps + h.beeps.parBeeps, rest == 0 ? 2 : 3,
              reason: 'the beep of the second round is asked for');
          final flashes = h.flashTick;
          final before = h.state.elapsedMs;
          expect(before, greaterThan(0));

          async.elapse(const Duration(milliseconds: 280));
          expect(h.state.currentParIndex, 1);
          expect(h.state.elapsedMs, greaterThanOrEqualTo(before));
          expect(h.flashTick, flashes);

          async.elapse(const Duration(milliseconds: 20));
          expect(h.state.currentParIndex, 2);
          expect(h.state.elapsedMs, 0);
          expect(h.flashTick, flashes + 1);
        });
      });
    }

    test('with a Beep latency offset the next round waits for that instead',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(100)(s).copyWith(
            audioLatencyOffsetMs: 400,
            drillMode: DrillMode.par,
            parDurationMs: 1000,
            parRepeatCount: 2,
            parIntervalMs: 0,
          ),
          async,
        );
        h.startRun(async);
        async.elapse(const Duration(milliseconds: 1000 + 380));
        expect(h.state.currentParIndex, 1);
        async.elapse(const Duration(milliseconds: 20));
        expect(h.state.currentParIndex, 2);
      });
    });

    test(
        'a beep heard before its round is on screen sets that round right, '
        'and leaves the time on screen alone', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(300)(s).copyWith(
            drillMode: DrillMode.par,
            parDurationMs: 1000,
            parRepeatCount: 2,
            parIntervalMs: 0,
          ),
          async,
        );
        final real = Stopwatch()..start();
        h.startRun(async);
        wait(500);
        final before = shownAfterTick(h, async);
        expect(before, greaterThanOrEqualTo(150));

        async.elapse(const Duration(milliseconds: 1000 - 60 + 5));
        expect(h.beeps.parBeeps, 1);
        // It sounded 200 ms after it was asked for, just now.
        final beepMs = real.elapsedMilliseconds + 200;
        h.source.hearBeep(beepMs);
        h.source.fire(beepMs + 500);
        async.flushMicrotasks();
        expect(h.state.shots.single.timeMs, 500);
        expect(h.state.shots.single.cycleIndex, 2);

        expect(shownAfterTick(h, async), greaterThanOrEqualTo(before));
        expect(h.state.currentParIndex, 1);
        async.elapse(const Duration(milliseconds: 300));
        expect(h.state.currentParIndex, 2);
      });
    });

    for (final onScreen in [false, true]) {
      test(
          'a beep heard ${onScreen ? 'after' : 'before'} its round is on '
          'screen corrects the shots of that round, and no earlier one', () {
        fakeAsync((async) {
          final h = TimerHarness(prefs);
          h.settings(
            (s) => instant(300)(s).copyWith(
              drillMode: DrillMode.par,
              parDurationMs: 1000,
              parRepeatCount: 2,
              parIntervalMs: 0,
            ),
            async,
          );
          final real = Stopwatch()..start();
          h.startRun(async);
          h.source.hearBeep(300);
          h.source.fire(900);
          async.flushMicrotasks();
          expect(h.state.shots.single.timeMs, 600);

          async.elapse(const Duration(milliseconds: 1000));
          expect(h.beeps.parBeeps, 1);
          // It sounds 200 ms after it was asked for. Until it is heard, a
          // shot counts from the request.
          final beepMs = real.elapsedMilliseconds + 200;
          h.source.fire(beepMs + 500);
          async.flushMicrotasks();
          expect(h.state.shots.last.timeMs, greaterThanOrEqualTo(700));

          if (onScreen) async.elapse(const Duration(milliseconds: 300));
          expect(h.state.currentParIndex, onScreen ? 2 : 1);
          h.source.hearBeep(beepMs);
          async.flushMicrotasks();

          h.stopRun(async);
          expect(
            [
              for (final s in h.store.strings.single.shots)
                (s.cycleIndex, s.timeMs),
            ],
            [(1, 600), (2, 500)],
          );
        });
      });
    }

    test('with no rest a round shows its own shots, and its own number', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(100)(s).copyWith(
            drillMode: DrillMode.par,
            parDurationMs: 1000,
            parRepeatCount: 3,
            parIntervalMs: 0,
          ),
          async,
        );
        h.startRun(async);
        h.source.fire(700);
        async.flushMicrotasks();
        expect(h.state.currentCycleShotCount, 1);

        for (final round in [2, 3]) {
          async.elapse(const Duration(milliseconds: 1000 + 100));
          expect(h.state.currentParIndex, round);
          expect(h.state.currentCycleShots, isEmpty);
          h.source.fire(700);
          async.flushMicrotasks();
          expect(h.state.currentCycleShotCount, 1, reason: 'round $round');
          expect(h.state.shots.last.cycleIndex, round);
        }

        // The last par beep begins no round.
        async.elapse(const Duration(milliseconds: 1500));
        expect(h.beeps.parBeeps, 3);
        expect(h.state.currentParIndex, 3);
      });
    });

    test('STOP between a beep and the round it begins ends the run as usual',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => instant(300)(s).copyWith(
            drillMode: DrillMode.par,
            parDurationMs: 1000,
            parRepeatCount: 2,
            parIntervalMs: 0,
          ),
          async,
        );
        h.startRun(async);
        h.source.fire(700);
        async.elapse(const Duration(milliseconds: 1100));
        expect(h.beeps.parBeeps, 1);
        expect(h.state.currentParIndex, 1);
        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);

        async.elapse(const Duration(seconds: 1));
        expect(h.phase, TimerPhase.finished);
        expect(h.state.currentParIndex, 1, reason: 'nothing fires after STOP');
      });
    });

    test('does not count before the start beep', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 1000),
          async,
        );
        h.startRun(async);
        expect(h.phase, TimerPhase.countdown);

        wait(120);
        expect(shownAfterTick(h, async), 0);
      });
    });
  });
}
