// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';

import 'timer_harness.dart';

/// Drives a whole run through `TimerNotifier` with fakes behind the four
/// ports, under FakeAsync so beep delays and save latency are deterministic.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('a run that detected nothing', () {
    test('is not saved, and adding a shot by hand saves it once even on a '
        'double tap', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);

        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        h.stopRun(async);
        expect(h.state.nothingRecorded, isTrue);
        expect(h.store.strings, isEmpty);

        h.store.insertDelay = const Duration(milliseconds: 50);
        h.timer.addManualShot();
        h.timer.addManualShot(); // second tap while the first save is in flight
        async.elapse(const Duration(milliseconds: 200));

        expect(h.store.strings, hasLength(1));
        expect(h.store.strings.single.shots, hasLength(2));
        final state = h.state;
        expect(state.savedStringId, h.store.strings.single.id);
        expect(state.shots, hasLength(2));
        expect(state.error, isNull);
      });
    });

    test('a failed save is reported and can be retried', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.stopRun(async);

        h.store.failInserts = true;
        h.timer.addManualShot();
        async.elapse(const Duration(milliseconds: 10));
        expect(h.state.error, 'errors.saveFailed');
        expect(h.state.savedStringId, isNull);

        h.store.failInserts = false;
        h.timer.addManualShot();
        async.elapse(const Duration(milliseconds: 10));
        expect(h.store.strings, hasLength(1));
        expect(h.store.strings.single.shots, hasLength(2));
      });
    });
  });

  group('beep signals', () {
    test('flash and haptic are delayed by the latency estimate', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(
            delayMode: DelayMode.instant,
            hapticOnBeep: true,
            beepLatencyEstimateMs: 200,
          ),
          async,
        );
        h.timer.start();
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.running);
        expect(h.beeps.startBeeps, 1);

        async.elapse(const Duration(milliseconds: 150));
        expect(h.flashTick, 0, reason: 'signals wait for the audible beep');
        expect(h.env.vibrations, 0);

        async.elapse(const Duration(milliseconds: 100));
        expect(h.flashTick, 1);
        expect(h.env.vibrations, 1);
      });
    });

    test('the flash counter survives a new run, so the start flash shows',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);

        h.startRun(async);
        async.elapse(const Duration(milliseconds: 100));
        expect(h.flashTick, 1);
        h.stopRun(async);

        h.startRun(async);
        expect(h.flashTick, 1, reason: 'no reset to zero on re-run');
        async.elapse(const Duration(milliseconds: 100));
        expect(h.flashTick, 2, reason: 'the new start beep still flashes');
      });
    });

    test('pending signals are cancelled by STOP', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(
            delayMode: DelayMode.instant,
            drillMode: DrillMode.par,
            parDurationMs: 2000,
            parRepeatCount: 1,
            beepLatencyEstimateMs: 300,
          ),
          async,
        );
        h.startRun(async);
        async.elapse(const Duration(milliseconds: 400));
        expect(h.flashTick, 1);

        // Par beep fires at 2.0 s; stop 100 ms after it, before its signal.
        async.elapse(const Duration(milliseconds: 1700));
        expect(h.beeps.parBeeps, 1);
        h.stopRun(async);
        async.elapse(const Duration(seconds: 3));
        expect(h.flashTick, 1, reason: 'no flash after the run ended');
      });
    });
  });

  group('double taps', () {
    test('START twice starts one run', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.timer.start();
        h.timer.start();
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 10));
        expect(h.phase, TimerPhase.running);
        expect(h.source.startCalls, 1);
      });
    });

    test('STOP while the mic is still starting cancels the run', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 2000),
          async,
        );
        h.source.startDelay = const Duration(milliseconds: 500);
        h.timer.start();
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.countdown,
            reason: 'the countdown shows before the mic is up');

        h.timer.stop(); // during the mic start
        async.elapse(const Duration(milliseconds: 100));
        expect(h.phase, TimerPhase.countdown,
            reason: 'nothing to tear down yet; the cancel waits for the mic');

        async.elapse(const Duration(milliseconds: 500));
        expect(h.phase, TimerPhase.idle);
        expect(h.source.stopCalls, 1);
        async.elapse(const Duration(seconds: 3));
        expect(h.beeps.startBeeps, 0, reason: 'no beep after cancel');
        expect(h.store.strings, isEmpty);
      });
    });

    test('a mic that fails to start returns to idle with an error', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 2000),
          async,
        );
        h.source.failStart = true;
        h.timer.start();
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 10));
        final state = h.state;
        expect(state.phase, TimerPhase.idle);
        expect(state.error, 'errors.micStartFailed');
        async.elapse(const Duration(seconds: 3));
        expect(h.beeps.startBeeps, 0);
      });
    });

    test('STOP twice saves one string', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.timer.addManualShot();
        async.flushMicrotasks();

        h.store.insertDelay = const Duration(milliseconds: 50);
        h.timer.stop();
        h.timer.stop();
        async.elapse(const Duration(milliseconds: 200));
        expect(h.phase, TimerPhase.finished);
        expect(h.store.strings, hasLength(1));
        expect(h.store.strings.single.shots, hasLength(1));
      });
    });
  });

  group('a run asked to end by itself', () {
    // Par 2 s x 3 with 1 s between the cycles: the last beep is the end of
    // the third cycle, 8 s after the start beep.
    AppSettings par(AppSettings s) => s.copyWith(
          delayMode: DelayMode.instant,
          drillMode: DrillMode.par,
          parDurationMs: 2000,
          parRepeatCount: 3,
          parIntervalMs: 1000,
        );
    const lastBeep = Duration(seconds: 8);
    const tail = Duration(milliseconds: TimerNotifier.endTailMs);

    test('ends a moment after the last par beep, not at an earlier one', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();

        async.elapse(lastBeep + tail - const Duration(milliseconds: 20));
        expect(h.beeps.parBeeps, 3);
        expect(h.phase, TimerPhase.running, reason: 'the tail is not over');

        async.elapse(const Duration(milliseconds: 40));
        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isTrue);
        expect(h.source.stopCalls, 1);
      });
    });

    test('a stage drill ends after its stage beep', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(
            delayMode: DelayMode.instant,
            drillMode: DrillMode.stage,
            stageDurationMs: 5000,
          ),
          async,
        );
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 5) + tail);
        async.elapse(const Duration(milliseconds: 20));
        expect(h.beeps.parBeeps, 1);
        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isTrue);
      });
    });

    test('the last beep still flashes, and a shot fired on it is saved under '
        'the label', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => par(s).copyWith(beepLatencyEstimateMs: 300), async);
        h.timer.start(endsByItself: true, label: 'Warm-up · Bill Drill');
        async.flushMicrotasks();
        async.elapse(lastBeep + const Duration(milliseconds: 100));
        final before = h.flashTick;
        h.source.fire(8050);
        async.elapse(tail);

        expect(h.flashTick, before + 1, reason: 'the flash waits 300 ms');
        expect(h.phase, TimerPhase.finished);
        expect(h.store.strings.single.shots, hasLength(1));
        expect(h.store.strings.single.label, 'Warm-up · Bill Drill');
        expect(h.state.savedStringId, h.store.strings.single.id);
      });
    });

    test('without the option the run goes on until STOP', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.startRun(async);
        async.elapse(const Duration(minutes: 5));
        expect(h.phase, TimerPhase.running);

        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isFalse);
      });
    });

    test('a drill without a last beep runs until STOP all the same', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 5));
        expect(h.phase, TimerPhase.running);
      });
    });

    test('STOP before the last beep ends it as usual, and nothing fires '
        'afterwards', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 4));
        h.stopRun(async);

        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isFalse);
        expect(h.env.foreground, isFalse,
            reason: 'STOP lets go of the service');
        async.elapse(const Duration(seconds: 30));
        expect(h.source.stopCalls, 1);
        expect(h.beeps.parBeeps, 1);
      });
    });

    test('a STOP tapped while the run is already ending still counts as the '
        "user's", () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1));
        h.source.fire(1000);
        // The save takes a while, and STOP is still on screen during it.
        h.store.insertDelay = const Duration(milliseconds: 200);
        async.elapse(lastBeep + tail - const Duration(milliseconds: 950));
        expect(h.phase, TimerPhase.running, reason: 'ending, not yet ended');
        expect(h.source.stopCalls, 1);

        h.timer.stop();
        async.elapse(const Duration(milliseconds: 300));
        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isFalse);
        expect(h.store.strings, hasLength(1));
      });
    });

    test('keeps the wake lock and the service for what follows, until they '
        'are released', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.phase, TimerPhase.finished);
        expect(h.env.foreground, isTrue);
        expect(h.env.awake, isTrue);

        h.timer.releaseKeepAlive();
        async.flushMicrotasks();
        expect(h.env.foreground, isFalse);
        expect(h.env.awake, isFalse);
      });
    });

    test('the next run takes over what was kept, and its STOP releases it',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.env.foreground, isTrue);

        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        expect(h.state.endedByItself, isFalse);
        h.stopRun(async);
        expect(h.env.foreground, isFalse);
        // Nothing is left to release.
        h.env.foreground = true;
        h.timer.releaseKeepAlive();
        async.flushMicrotasks();
        expect(h.env.foreground, isTrue);
      });
    });

    test('a release asked for while the next run is starting is left to that '
        'run', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));

        // The start takes its time, and the release lands in that wait.
        h.source.permissionDelay = const Duration(milliseconds: 300);
        h.timer.start();
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.finished, reason: 'not showing yet');
        h.timer.releaseKeepAlive();
        async.elapse(const Duration(milliseconds: 400));

        expect(h.phase, TimerPhase.running);
        expect(h.env.awake, isTrue);
        expect(h.env.foreground, isTrue);
        h.stopRun(async);
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);
      });
    });

    test('a start called off before it shows leaves the last result as it '
        'was and holds nothing', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.state.nothingRecorded, isTrue);
        final beepsSoFar = h.beeps.startBeeps;

        h.source.permissionDelay = const Duration(milliseconds: 300);
        h.timer.start();
        async.flushMicrotasks();
        h.timer.stop();
        async.elapse(const Duration(milliseconds: 400));

        expect(h.state.nothingRecorded, isTrue);
        expect(h.source.startCalls, 1, reason: 'the mic was not started');
        expect(h.beeps.startBeeps, beepsSoFar);
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);

        // The run that detected nothing can still be saved with a shot.
        h.press(h.timer.addManualShot, async);
        expect(h.store.strings.single.shots, hasLength(1));

        // And the next START is taken as usual.
        h.source.permissionDelay = Duration.zero;
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        h.stopRun(async);
      });
    });

    test('the run that follows does not ask for the service once more', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.env.foregroundStarts, 1);

        // It is still running. Asking again would also ask again for a
        // notification permission that was refused.
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        expect(h.env.foreground, isTrue);
        expect(h.env.foregroundStarts, 1);
        h.stopRun(async);
        expect(h.env.foreground, isFalse);

        // Nothing is kept now, so a plain START asks for it.
        h.startRun(async);
        expect(h.env.foregroundStarts, 2);
        h.stopRun(async);
      });
    });

    test(
        'a run that follows but whose mic will not start lets go of what '
        'was kept', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.env.foreground, isTrue);
        expect(h.env.awake, isTrue);

        h.source.failStart = true;
        h.startRun(async);
        expect(h.phase, TimerPhase.idle);
        expect(h.state.error, 'errors.micStartFailed');
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);
      });
    });

    test(
        'a run that follows starts without a wake lock that will not come '
        'on again', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));

        h.env.failAwakeOn = true;
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        expect(h.state.error, isNull);
        expect(h.source.startCalls, 2);
        h.stopRun(async);
        expect(h.env.foreground, isFalse);
      });
    });

    test('a run that cannot start leaves the last result as it is', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.state.nothingRecorded, isTrue);
        // Nothing follows by itself, as after the last drill of a playlist.
        h.press(h.timer.releaseKeepAlive, async);
        expect(h.env.foreground, isFalse);

        h.env.failForegroundOn = true;
        h.startRun(async);
        expect(h.phase, TimerPhase.finished);
        expect(h.state.nothingRecorded, isTrue);
        expect(h.state.error, 'errors.startFailed');
        expect(h.state.endedByItself, isFalse);
        expect(h.source.startCalls, 1, reason: 'the mic was not started');
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);

        // The run that detected nothing can still be saved with a shot.
        h.press(h.timer.addManualShot, async);
        expect(h.store.strings.single.shots, hasLength(1));
      });
    });
  });

  group('the wake lock and the service', () {
    AppSettings instant(AppSettings s) =>
        s.copyWith(delayMode: DelayMode.instant);

    test(
        'a run has the screen from START to its end, whatever "Keep screen '
        'awake" says', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 2000),
          async,
        );
        expect(h.container.read(settingsProvider).keepScreenAwake, isFalse);
        expect(h.env.awake, isFalse);

        h.startRun(async);
        expect(h.phase, TimerPhase.countdown);
        expect(h.env.awake, isTrue, reason: 'from the countdown on');
        async.elapse(const Duration(seconds: 3));
        expect(h.phase, TimerPhase.running);
        expect(h.env.awake, isTrue);

        h.stopRun(async);
        expect(h.env.awake, isFalse);
      });
    });

    test('with "Keep screen awake" on, the screen stays on after the run', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs, keepAwake: true);
        h.settings(instant, async);
        h.startRun(async);
        expect(h.env.awake, isTrue);
        h.source.fire(400);
        h.stopRun(async);

        expect(h.phase, TimerPhase.finished);
        expect(h.env.awake, isTrue);
        expect(h.env.foreground, isFalse, reason: 'the screen only');

        // RESET, and a run that is called off, leave it on as well.
        h.timer.reset();
        async.flushMicrotasks();
        expect(h.env.awake, isTrue);
        h.source.permissionDelay = const Duration(milliseconds: 300);
        h.timer.start();
        async.flushMicrotasks();
        h.timer.stop();
        async.elapse(const Duration(milliseconds: 400));
        expect(h.phase, TimerPhase.idle);
        expect(h.env.awake, isTrue);
      });
    });

    test('a run that is reset lets go of the screen and the service', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        expect(h.env.awake, isTrue);
        expect(h.env.foreground, isTrue);

        h.timer.reset();
        async.flushMicrotasks();
        expect(h.phase, TimerPhase.idle);
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isFalse);
      });
    });

    test(
        '"Keep screen awake" switched off during a run counts when the run '
        'ends', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs, keepAwake: true);
        h.settings(instant, async);
        h.startRun(async);

        h.settings((s) => s.copyWith(keepScreenAwake: false), async);
        expect(h.phase, TimerPhase.running);
        expect(h.env.awake, isTrue, reason: 'the run holds it');
        h.stopRun(async);
        expect(h.env.awake, isFalse);
      });
    });

    test(
        '"Keep screen awake" switched on during a run keeps the screen on '
        'after it', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);

        h.settings((s) => s.copyWith(keepScreenAwake: true), async);
        h.stopRun(async);
        expect(h.env.awake, isTrue);
      });
    });

    test('a wake lock that will not come on does not stop the start', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.env.failAwakeOn = true;
        h.startRun(async);

        // The timer works with a screen that dims, so the run goes ahead
        // and says nothing of it.
        expect(h.phase, TimerPhase.running);
        expect(h.state.error, isNull);
        expect(h.source.startCalls, 1);
        expect(h.beeps.startBeeps, 1);
        expect(h.env.awake, isFalse);
        expect(h.env.foreground, isTrue);

        h.source.fire(400);
        async.flushMicrotasks();
        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);
        expect(h.store.strings.single.shots, hasLength(1));
        expect(h.env.foreground, isFalse);

        // The next run asks for the screen again.
        h.env.failAwakeOn = false;
        h.startRun(async);
        expect(h.env.awake, isTrue);
        h.stopRun(async);
        expect(h.env.awake, isFalse);
      });
    });

    test('a service that will not start gives the wake lock back', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.env.failForegroundOn = true;
        h.startRun(async);

        expect(h.phase, TimerPhase.idle);
        expect(h.state.error, 'errors.startFailed');
        expect(h.source.startCalls, 0);
        expect(h.env.foregroundStarts, 1);
        expect(h.env.awake, isFalse, reason: 'taken a moment before');
        expect(h.env.foreground, isFalse);
      });
    });

    test('a start that fails the same way again says so again', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.env.failForegroundOn = true;
        // The Timer tab shows an error when it changes.
        final shown = <String?>[];
        h.container.listen(
          timerProvider.select((s) => s.error),
          (_, error) => shown.add(error),
        );

        h.startRun(async);
        h.startRun(async);
        expect(shown, ['errors.startFailed', null, 'errors.startFailed']);
      });
    });

    test('a wake lock that will not go keeps neither the service nor the '
        'string', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        h.source.fire(400);
        async.flushMicrotasks();
        expect(h.env.foreground, isTrue);

        h.env.failAwakeOff = true;
        h.stopRun(async);
        expect(h.phase, TimerPhase.finished);
        expect(h.store.strings.single.shots, hasLength(1));
        expect(h.env.foreground, isFalse);
      });
    });
  });
}
