// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/app_busy_provider.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/mic_access_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';

import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/services/watch_link.dart';

import 'timer_harness.dart';

class _EmptyHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => [];
}

/// Drives a whole run through `TimerNotifier` with fakes behind the four
/// ports, under FakeAsync so beep delays and save latency are deterministic.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('a start says so from the tap on, until the run shows or nothing '
      'comes of it', () {
    // Issue #160: until then the last screen is still up, and whatever its
    // buttons open would cover the run's STOP.
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
      expect(h.state.starting, isFalse);
      h.source.permissionDelay = const Duration(milliseconds: 100);

      h.timer.start();
      expect(h.state.starting, isTrue, reason: 'in the same turn');
      expect(h.phase, TimerPhase.idle);
      expect(h.container.read(runInProgressProvider), isTrue);
      async.elapse(const Duration(milliseconds: 200));
      expect(h.phase, TimerPhase.running);
      expect(h.state.starting, isFalse);
      h.stopRun(async);
      expect(h.container.read(runInProgressProvider), isFalse);

      // Refused, failed and called off: each gives the screen back.
      for (final (what, change) in <(String, void Function(bool))>[
        ('refused', (on) => h.source.permissionGranted = !on),
        ('no service', (on) => h.env.failForegroundOn = on),
        ('no microphone', (on) => h.source.failStart = on),
        ('called off', (on) {
          if (on) scheduleMicrotask(h.timer.stop);
        }),
      ]) {
        change(true);
        h.timer.start();
        expect(h.state.starting, isTrue, reason: what);
        async.elapse(const Duration(milliseconds: 300));
        expect(h.state.starting, isFalse, reason: what);
        expect(h.state.inProgress, isFalse, reason: what);
        expect(h.container.read(runInProgressProvider), isFalse, reason: what);
        change(false);
      }
    });
  });

  test('a shot for a run that is no longer there is turned down', () {
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
      final added = <bool>[];
      Future<void> add() async => added.add(await h.timer.addShotAfterRun(700));
      h.press(add, async);
      h.startRun(async);
      h.press(add, async);
      h.stopRun(async);
      h.press(add, async);
      expect(added, [false, false, true]);
      expect(h.store.strings.single.shots, hasLength(1));
    });
  });

  testWidgets('shell observes phone events and route readiness until disposal',
      (tester) async {
    final h = TimerHarness(prefs,
        overrides: [historyProvider.overrideWith(_EmptyHistory.new)]);
    await h.container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(delayMode: DelayMode.instant));
    final states = <Map<dynamic, dynamic>>[];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WatchLink.channel, (call) async {
      if (call.method == 'state') states.add(call.arguments as Map);
      return call.method == 'ready' ? true : null;
    });
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(UncontrolledProviderScope(
        container: h.container,
        child: MaterialApp(
            navigatorKey: navigator,
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate
            ],
            home: const MainShell())));
    for (var i = 0; find.byType(MainShell).evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pump();
    expect(states.last['ready'], true);
    navigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pump();
    expect(states.last['ready'], false);
    navigator.currentState!.pop();
    await tester.pump();
    expect(states.last['ready'], true);
    await h.timer.start();
    await tester.pump();
    expect(states.last['phase'], 'running');
    await h.timer.stop();
    await tester.pump();
    expect(states.last['phase'], 'finished');
    expect(states.last['canStart'], true);
    await tester.pumpWidget(const SizedBox());
    final count = states.length;
    h.timer.reset();
    await tester.pump(const Duration(seconds: 2));
    expect(states.length, count,
        reason: 'unmounted shell owns no subscription or heartbeat');
    h.container.dispose();
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('remote readiness lost before capture prevents microphone launch', () {
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      h.timer.start(allowed: () async => false);
      async.flushMicrotasks();
      expect(h.source.startCalls, 0);
      expect(h.phase, TimerPhase.idle);
    });
  });

  test('remote readiness lost during mic setup aborts before beep', () {
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      var allowed = true;
      h.source.startDelay = const Duration(seconds: 2);
      h.timer.start(allowed: () async => allowed);
      async.flushMicrotasks();
      allowed = false;
      async.elapse(const Duration(seconds: 3));
      expect(h.beeps.startBeeps, 0);
      expect(h.phase, TimerPhase.idle);
    });
  });

  testWidgets(
      'phone and watch commands publish authoritative phases and readiness',
      (tester) async {
    final h = TimerHarness(prefs);
    await h.container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(delayMode: DelayMode.instant));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final states = <Map<dynamic, dynamic>>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WatchLink.channel, (call) async {
      if (call.method == 'state') states.add(call.arguments as Map);
      return call.method == 'ready' ? true : null;
    });
    final link = WatchLink(
      read: () => h.container.read(timerProvider),
      start: (allowed) => h.timer.start(allowed: allowed),
      stop: () => h.timer.stop(),
      screenReady: () => true,
      canStart: () => h.timer.canStart,
    );
    final subscription =
        h.container.listen(timerProvider, (_, __) => link.stateChanged());
    Future<Map<dynamic, dynamic>> command(String action) async {
      const codec = StandardMethodCodec();
      ByteData? reply;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          WatchLink.channel.name,
          codec.encodeMethodCall(MethodCall('command', {
            'id': 'test-$action',
            'action': action,
            'expires': DateTime.now().millisecondsSinceEpoch + 5000,
          })),
          (data) => reply = data);
      await tester.pump();
      return codec.decodeEnvelope(reply!) as Map;
    }

    await h.timer.start(); // Phone Start
    await h.timer.addManualShot();
    await tester.pump(); // No heartbeat advanced
    expect(states.last['phase'], 'running');
    expect(states.last['ready'], true, reason: 'running is not unavailable');
    h.store.insertDelay = const Duration(milliseconds: 500);
    final stop = h.timer.stop(); // Phone Stop
    await tester.pump();
    await link.publish();
    expect(states.last['canStart'], false, reason: 'saving still owns the run');
    await tester.pump(const Duration(milliseconds: 500));
    await stop;
    await tester.pump();
    expect(states.last['phase'], 'finished');
    expect(states.last['canStart'], true, reason: 'Again after teardown');
    expect(states.last['count'], 1);
    h.store.insertDelay = Duration.zero;
    final stops = h.source.stopCalls;
    h.timer.reset(); // Phone Reset
    await tester.pump();
    expect(states.last['phase'], 'idle');
    expect(states.last['canStart'], true);
    expect(h.source.stopCalls, stops,
        reason: 'reset of finished data must not launch unawaited teardown');
    expect((await command('start'))['accepted'], true);
    expect(h.phase, TimerPhase.running);
    expect((await command('stop'))['accepted'], true);
    expect(h.phase, TimerPhase.finished);
    expect(states.last['canStart'], true);
    await h.container.read(settingsProvider.notifier).update(
        (s) => s.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 2000));
    expect((await command('start'))['accepted'], true);
    expect(h.phase, TimerPhase.countdown);
    expect((await command('stop'))['accepted'], true);
    expect(h.phase, TimerPhase.idle, reason: 'watch Cancel reflected on phone');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect((await command('start'))['accepted'], false);
    expect(h.phase, TimerPhase.idle);
    expect(states.last['ready'], false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    subscription.close();
    link.dispose();
    h.container.dispose();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WatchLink.channel, null);
  });

  test('stop acknowledgement waits for startup cancellation and teardown', () {
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
      h.source.startDelay = const Duration(milliseconds: 500);
      h.timer.start();
      async.flushMicrotasks();
      var stopped = false;
      h.timer.stop().then((_) => stopped = true);
      async.flushMicrotasks();
      expect(stopped, false, reason: 'mic startup still owns the run');
      async.elapse(const Duration(milliseconds: 500));
      expect(stopped, true);
      expect(h.phase, TimerPhase.idle);
      expect(h.timer.canStart, true);
      expect(h.beeps.startBeeps, 0);
      h.container.dispose();
    });
  });

  test('pending stop save cannot overwrite a reset or a newer run', () {
    fakeAsync((async) {
      final h = TimerHarness(prefs);
      h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
      h.startRun(async);
      h.timer.addManualShot();
      async.flushMicrotasks();
      h.store.insertDelay = const Duration(milliseconds: 500);
      h.timer.stop();
      async.flushMicrotasks();
      var secondStopDone = false;
      h.timer.stop().then((_) => secondStopDone = true);
      h.timer.reset();
      h.timer.start();
      async.flushMicrotasks();
      expect(h.timer.canStart, false);
      expect(secondStopDone, false);
      expect(h.phase, TimerPhase.running, reason: 'save still owns old run');
      expect(h.source.startCalls, 1);
      async.elapse(const Duration(milliseconds: 500));
      expect(secondStopDone, true);
      expect(h.phase, TimerPhase.finished);
      expect(h.timer.canStart, true);
      h.timer.reset();
      h.startRun(async);
      async.elapse(const Duration(seconds: 1));
      expect(h.phase, TimerPhase.running);
      expect(h.container.read(timerProvider).shotCount, 0);
      expect(h.store.strings, hasLength(1));
      h.container.dispose();
    });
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
        h.timer.addShotAfterRun(1500);
        // A second shot, an earlier one, while the first save is in flight.
        h.timer.addShotAfterRun(900);
        async.elapse(const Duration(milliseconds: 200));

        expect(h.store.strings, hasLength(1));
        final saved = h.store.strings.single;
        expect([for (final s in saved.shots) s.timeMs], [900, 1500]);
        expect([for (final s in saved.shots) s.index], [0, 1]);
        expect([for (final s in saved.shots) s.stringId], [saved.id, saved.id]);
        final state = h.state;
        expect(state.savedStringId, saved.id);
        expect([for (final s in state.shots) s.timeMs], [900, 1500]);
        expect(state.error, isNull);
      });
    });

    test('a failed save is reported, and the next shot saves both', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.stopRun(async);

        h.store.failInserts = true;
        h.timer.addShotAfterRun(1500);
        async.elapse(const Duration(milliseconds: 10));
        expect(h.state.saveFailure, SaveFailure.other);
        expect(h.state.savedStringId, isNull);

        h.store.failInserts = false;
        h.timer.addShotAfterRun(700);
        async.elapse(const Duration(milliseconds: 10));
        expect(h.store.strings, hasLength(1));
        expect(
          [for (final s in h.store.strings.single.shots) s.timeMs],
          [700, 1500],
        );
        expect(h.state.saveFailure, isNull);
      });
    });
  });

  // Issue #120: a string that could not be saved is saved with a tap, and
  // without a shot nobody fired.
  group('a save that failed', () {
    List<int> times(Iterable<Shot> shots) => [for (final s in shots) s.timeMs];

    /// A run with one shot. [fail] breaks the store before STOP.
    TimerHarness run(FakeAsync async, {bool fail = true}) {
      final h = TimerHarness(prefs);
      h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
      h.startRun(async);
      h.source.fire(5000);
      async.flushMicrotasks();
      h.store.failInserts = fail;
      h.stopRun(async);
      expect(h.phase, TimerPhase.finished);
      return h;
    }

    test('is tried again with the string as it is', () {
      fakeAsync((async) {
        final h = run(async);
        final shown = times(h.state.shots);
        expect(shown, hasLength(1));
        expect(h.state.saveFailure, SaveFailure.other);
        expect(h.state.error, isNull, reason: 'the panel says it');
        expect(h.state.unsaved, isTrue);

        // Still broken: nothing changes, and it can be tried once more.
        h.press(h.timer.saveAgain, async);
        expect(h.state.saveFailure, SaveFailure.other);
        expect(h.store.strings, isEmpty);

        h.store.failInserts = false;
        h.press(h.timer.saveAgain, async);
        final saved = h.store.strings.single;
        expect(times(saved.shots), shown);
        expect(saved.shots.single.manual, isFalse);
        expect(times(h.state.shots), shown);
        expect(h.state.savedStringId, saved.id);
        expect(h.state.savedAt, saved.createdAt);
        expect(h.state.saveFailure, isNull);

        // Nothing left to save.
        h.press(h.timer.saveAgain, async);
        expect(h.store.strings, hasLength(1));
      });
    });

    test('two quick taps save one string', () {
      fakeAsync((async) {
        final h = run(async);
        h.store
          ..failInserts = false
          ..insertDelay = const Duration(milliseconds: 50);
        h.timer.saveAgain();
        h.timer.saveAgain();
        async.elapse(const Duration(milliseconds: 200));
        expect(h.store.strings, hasLength(1));
        expect(h.state.saveFailure, isNull);
      });
    });

    test('says when the storage is full', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.source.fire(5000);
        async.flushMicrotasks();
        h.store
          ..failInserts = true
          ..failure = const FileSystemException(
              'write failed', '/data', OSError('No space left on device', 28));
        h.stopRun(async);
        expect(h.state.saveFailure, SaveFailure.storageFull);

        // The next try can fail for another reason.
        h.store.failure = StateError('locked');
        h.press(h.timer.saveAgain, async);
        expect(h.state.saveFailure, SaveFailure.other);
      });
    });

    test('of a shot added to a saved string is tried again too', () {
      fakeAsync((async) {
        final h = run(async, fail: false);
        final id = h.store.strings.single.id;
        expect(h.state.savedStringId, id);

        h.store.failReplaces = true;
        h.press(() => h.timer.addShotAfterRun(700), async);
        // Playing a playlist does not take the shot away.
        h.timer.resetIfFinished();
        final shown = times(h.state.shots);
        expect(shown, hasLength(2));
        expect(h.state.saveFailure, SaveFailure.other);
        expect(h.store.strings.single.shots, hasLength(1));

        h.store.failReplaces = false;
        h.press(h.timer.saveAgain, async);
        expect(h.store.strings.single.id, id);
        expect(times(h.store.strings.single.shots), shown);
        expect(times(h.state.shots), shown);
        expect(h.state.saveFailure, isNull);
      });
    });

    test('of a shot, with the string saved already, makes no second string',
        () {
      fakeAsync((async) {
        final h = run(async);
        h.store
          ..failInserts = false
          ..failReplaces = true
          ..insertDelay = const Duration(milliseconds: 50);
        // A shot is added while the insert is under way: the row is made
        // without it, and writing it to the row fails.
        h.timer.saveAgain();
        h.timer.addShotAfterRun(700);
        async.elapse(const Duration(milliseconds: 200));
        expect(h.store.strings.single.shots, hasLength(1));
        expect(h.state.shots, hasLength(2));
        expect(h.state.saveFailure, SaveFailure.other);

        h.store.failReplaces = false;
        h.timer.saveAgain();
        async.elapse(const Duration(milliseconds: 200));
        expect(h.store.strings, hasLength(1));
        expect(times(h.store.strings.single.shots), times(h.state.shots));
        expect(h.state.saveFailure, isNull);
      });
    });

    test('of a shot leaves alone what was changed in Review since', () {
      fakeAsync((async) {
        final h = run(async, fail: false);
        final id = h.store.strings.single.id!;
        h.store.failReplaces = true;
        h.press(() => h.timer.addShotAfterRun(700), async);

        // In Review the shot of the run gets another time, and one more
        // shot is added.
        h.store.failReplaces = false;
        final edited = [
          Shot(stringId: id, index: 0, timeMs: 1500, manual: true),
          Shot(stringId: id, index: 1, timeMs: 2500, manual: true),
        ];
        h.store.replaceShots(id, edited);
        async.flushMicrotasks();
        // The result follows, with the shot that is still missing. Not
        // what another string holds.
        final held = h.store.strings.single;
        h.timer.showHeld(held);
        h.timer.showHeld(held.copyWith(id: id + 1, shots: const []));
        expect(times(h.state.shots), [700, 1500, 2500]);
        expect([for (final s in h.state.shots) s.index], [0, 1, 2]);
        expect(h.state.saveFailure, SaveFailure.other);

        h.press(h.timer.saveAgain, async);
        expect(times(h.store.strings.single.shots), [700, 1500, 2500]);
        expect(times(h.state.shots), [700, 1500, 2500]);
        expect(h.state.saveFailure, isNull);

        // Saved, it goes on following Review for as long as it shows (issue
        // #160).
        final later = held.copyWith(shots: edited, penaltyMs: 2000);
        h.timer.showHeld(later);
        expect(times(h.state.shots), [1500, 2500]);
        expect(h.state.totalMs, later.totalTimeMs);
        expect(h.state.totalMs, 4500);
        h.startRun(async);
        h.timer.showHeld(later);
        expect(h.state.shots, isEmpty, reason: 'a string is running');
        // The next string begins without it.
        h.source.fire(600);
        async.flushMicrotasks();
        h.stopRun(async);
        expect(h.state.penaltyMs, 0);
      });
    });

    test('of a shot takes along the shots added since, each of them once', () {
      fakeAsync((async) {
        final h = run(async, fail: false);
        final first = times(h.state.shots).single;
        h.store.addDelay = const Duration(milliseconds: 50);
        h.timer.addShotAfterRun(700);
        async.elapse(const Duration(milliseconds: 10));
        h.timer.addShotAfterRun(800);
        h.timer.addShotAfterRun(900);
        expect(times(h.state.shots), [700, 800, 900, first]);
        // The first is saved, the others are on their way.
        async.elapse(const Duration(milliseconds: 50));
        expect(times(h.store.strings.single.shots), [700, first]);
        expect(times(h.state.shots), [700, 800, 900, first]);
        async.elapse(const Duration(milliseconds: 300));
        expect(times(h.store.strings.single.shots), [700, 800, 900, first]);
        expect(times(h.state.shots), [700, 800, 900, first]);

        // The same when the first of them fails.
        h.store.failReplaces = true;
        h.timer.addShotAfterRun(100);
        async.elapse(const Duration(milliseconds: 10));
        h.timer.addShotAfterRun(200);
        async.elapse(const Duration(milliseconds: 300));
        expect(h.state.saveFailure, SaveFailure.other);
        expect(times(h.state.shots), [100, 200, 700, 800, 900, first]);
        h.store.failReplaces = false;
        h.timer.saveAgain();
        h.timer.saveAgain();
        async.elapse(const Duration(milliseconds: 300));
        expect(times(h.store.strings.single.shots), times(h.state.shots));
        expect(h.state.shots, hasLength(6));
        expect(h.state.saveFailure, isNull);
      });
    });

    for (final fails in [false, true]) {
      test(
          'of a shot is of its own string, not of the next one, '
          '${fails ? 'when it fails' : 'when it works'}', () {
        fakeAsync((async) {
          final h = run(async, fail: false);
          h.store.addDelay = const Duration(seconds: 10);
          h.timer.addShotAfterRun(700);
          async.flushMicrotasks();

          // The next string is over before that, and is being saved with a
          // shot added when the first save ends.
          h.startRun(async);
          h.stopRun(async);
          h.press(() => h.timer.addShotAfterRun(300), async);
          expect(h.store.strings, hasLength(2));
          async.elapse(const Duration(seconds: 5));
          h.timer.addShotAfterRun(400);
          h.store.failReplaces = fails;
          async.elapse(const Duration(seconds: 6));
          h.store.failReplaces = false;
          expect(h.store.strings.first.shots, hasLength(fails ? 1 : 2));
          expect(times(h.state.shots), [300, 400]);
          expect(h.state.saveFailure, isNull);

          h.timer.addShotAfterRun(500);
          async.elapse(const Duration(seconds: 30));
          expect(times(h.store.strings.last.shots), [300, 400, 500]);
          expect(times(h.state.shots), [300, 400, 500]);
          expect(h.state.saveFailure, isNull);
        });
      });
    }

    test('of a shot is over with the next string', () {
      fakeAsync((async) {
        final h = run(async, fail: false);
        h.store.failReplaces = true;
        h.press(() => h.timer.addShotAfterRun(700), async);
        expect(h.state.saveFailure, SaveFailure.other);
        h.store.failReplaces = false;

        h.startRun(async);
        h.source.fire(5000);
        async.flushMicrotasks();
        h.stopRun(async);
        h.press(() => h.timer.addShotAfterRun(300), async);
        expect(h.store.strings.last.shots, hasLength(2));
        expect(h.store.strings.first.shots, hasLength(1));

        // Dropped ("Delete all data"), it holds nothing up either.
        h.store.failReplaces = true;
        h.press(() => h.timer.addShotAfterRun(400), async);
        h.timer.reset();
        h.env.failForegroundOn = true;
        h.startRun(async);
        expect(h.state.error, 'errors.startFailed');
        h.timer.resetIfFinished();
        expect(h.state.error, isNull);
      });
    });

    test('keeps the string on screen when a playlist is played', () {
      fakeAsync((async) {
        final h = run(async);
        h.timer.resetIfFinished();
        expect(h.phase, TimerPhase.finished);
        expect(h.state.shots, hasLength(1));
        expect(h.state.saveFailure, SaveFailure.other);

        // Not while the next try is under way either.
        h.store
          ..failInserts = false
          ..insertDelay = const Duration(milliseconds: 50);
        h.timer.saveAgain();
        h.timer.resetIfFinished();
        expect(h.phase, TimerPhase.finished);
        async.elapse(const Duration(milliseconds: 200));

        // Saved, it goes like any other result.
        h.timer.resetIfFinished();
        expect(h.phase, TimerPhase.idle);
        expect(h.store.strings, hasLength(1));
      });
    });

    test('is still told when a playlist was played while it was under way', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.stopRun(async);
        h.store
          ..insertDelay = const Duration(milliseconds: 50)
          ..failInserts = true;
        h.timer.addShotAfterRun(700);
        h.timer.resetIfFinished();
        async.elapse(const Duration(milliseconds: 200));
        expect(h.phase, TimerPhase.finished);
        expect(times(h.state.shots), [700]);
        expect(h.state.saveFailure, SaveFailure.other);
      });
    });

    test('is no matter for a run without shots, which nothing saves', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        h.stopRun(async);
        expect(h.state.nothingRecorded, isTrue);
        h.press(h.timer.saveAgain, async);
        expect(h.store.strings, isEmpty);
        h.timer.resetIfFinished();
        expect(h.phase, TimerPhase.idle);
      });
    });

    test('or a slow save is of its own string, not of the next one', () {
      fakeAsync((async) {
        final h = run(async);
        final first = times(h.state.shots);
        h.store
          ..failInserts = false
          ..insertDelay = const Duration(seconds: 10);
        h.timer.saveAgain();

        // The next string is over before the save of the first one is.
        h.startRun(async);
        h.stopRun(async);
        expect(h.state.nothingRecorded, isTrue);
        async.elapse(const Duration(seconds: 10));
        expect(times(h.store.strings.single.shots), first);
        expect(h.state.nothingRecorded, isTrue);
        expect(h.state.shots, isEmpty);
      });
    });

    test('keeps as many strings as are set by the time it works', () {
      fakeAsync((async) {
        final h = run(async);
        h.settings((s) => s.copyWith(historyCap: 1000), async);
        h.store.failInserts = false;
        h.press(h.timer.saveAgain, async);
        expect(h.store.lastCap, 1000);
      });
    });

    test('is over with the next start', () {
      fakeAsync((async) {
        final h = run(async);
        h.store.failInserts = false;
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        expect(h.state.saveFailure, isNull);
        h.press(h.timer.saveAgain, async);
        expect(h.store.strings, isEmpty);
      });
    });

    test('is still told when the next start does not come about', () {
      fakeAsync((async) {
        final h = run(async);
        h.env.failForegroundOn = true;
        h.startRun(async);
        expect(h.state.error, 'errors.startFailed');
        expect(h.state.shots, hasLength(1));
        expect(h.state.saveFailure, SaveFailure.other);
        h.store.failInserts = false;
        h.press(h.timer.saveAgain, async);
        expect(h.store.strings, hasLength(1));
      });
    });
  });

  // Issue #118: once the run is over, a shot is added at the time the
  // shooter gives, and the app makes none up.
  group('a shot added after the run', () {
    AppSettings instant(AppSettings s) =>
        s.copyWith(delayMode: DelayMode.instant);

    // The clock of a run is a real stopwatch: fake time does not move it.
    // What is read off it is held against wide ranges: a wait can end a
    // millisecond early, and a busy machine adds time of its own.
    void wait(int ms) => sleep(Duration(milliseconds: ms));

    List<int> times(Iterable<Shot> shots) => [for (final s in shots) s.timeMs];

    test('the time of STOP is the tap, not the moment the mic was let go', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        wait(60);
        h.source.stopTakes = const Duration(milliseconds: 600);
        h.stopRun(async);

        expect(h.phase, TimerPhase.finished);
        // The 60 ms and what the test itself took, without the 600 ms.
        expect(h.timer.stopTimeMs, inInclusiveRange(50, 500));
      });
    });

    test('the one tap of a running string adds nothing once the run is over',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        h.stopRun(async);
        expect(h.state.nothingRecorded, isTrue);

        // It took the time of the tap. After the run that is no shot's time.
        h.press(h.timer.addManualShot, async);
        expect(h.state.shots, isEmpty);
        expect(h.state.nothingRecorded, isTrue);
        expect(h.store.strings, isEmpty);
      });
    });

    test('a run that detected nothing is saved with exactly the typed time',
        () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        h.stopRun(async);
        expect(h.store.strings, isEmpty);

        h.press(() => h.timer.addShotAfterRun(2370), async);

        final saved = h.store.strings.single;
        expect(times(saved.shots), [2370]);
        expect(saved.shots.single.manual, isTrue);
        expect(times(h.state.shots), [2370]);
        expect(h.state.savedStringId, saved.id);
        expect(h.state.nothingRecorded, isFalse);
      });
    });

    test('a typed time goes to its place among the detected shots', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);
        h.startRun(async);
        h.source.fire(1000);
        h.source.fire(3000);
        async.flushMicrotasks();
        h.stopRun(async);
        // Within a few ms of 1000 and 3000: the run began a moment after
        // the clock did.
        final detected = times(h.state.shots);
        expect(detected, hasLength(2));
        final id = h.store.strings.single.id;

        // Before the last shot, then after it.
        h.press(() => h.timer.addShotAfterRun(2000), async);
        h.press(() => h.timer.addShotAfterRun(3500), async);

        final expected = [detected[0], 2000, detected[1], 3500];
        for (final shots in [h.state.shots, h.store.strings.single.shots]) {
          expect(times(shots), expected);
          expect([for (final s in shots) s.manual], [false, true, false, true]);
          expect([for (final s in shots) s.index], [0, 1, 2, 3]);
        }
        // The same string, not a second one.
        expect(h.store.strings.single.id, id);
        expect(h.state.lastShot!.timeMs, 3500);
      });
    });

    test(
        'with par repeats the time of STOP counts within its cycle, and the '
        'shot goes into that cycle', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(
            delayMode: DelayMode.instant,
            drillMode: DrillMode.par,
            parDurationMs: 2000,
            parRepeatCount: 2,
            parIntervalMs: 1000,
          ),
          async,
        );
        h.startRun(async);
        h.source.fire(500);
        wait(700);
        // Past the start beep of the second cycle, 3 s into the run.
        async.elapse(const Duration(milliseconds: 3200));
        wait(40);
        h.stopRun(async);

        // The 40 ms of the second cycle, not the 740 ms of the whole run.
        expect(h.timer.stopTimeMs, inInclusiveRange(30, 600));

        h.press(() => h.timer.addShotAfterRun(1200), async);
        final shots = h.store.strings.single.shots;
        expect([for (final s in shots) s.cycleIndex], [1, 2]);
        expect(shots.last.timeMs, 1200);
        expect(shots.last.manual, isTrue);
      });
    });

    test('the end of a run that ends by itself is read off the clock too', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(
          (s) => s.copyWith(
            delayMode: DelayMode.instant,
            drillMode: DrillMode.par,
            parDurationMs: 2000,
          ),
          async,
        );
        h.press(() => h.timer.start(endsByItself: true), async);
        wait(60);
        async.elapse(const Duration(
          milliseconds: 2000 + TimerNotifier.endTailMs + 50,
        ));

        expect(h.phase, TimerPhase.finished);
        expect(h.state.endedByItself, isTrue);
        // What the real clock had run for: fake time brought the end about.
        expect(h.timer.stopTimeMs, greaterThanOrEqualTo(50));
      });
    });

    test('nothing is added before a run or while one is under way', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(instant, async);

        h.press(() => h.timer.addShotAfterRun(1000), async);
        expect(h.state.shots, isEmpty);

        h.startRun(async);
        h.press(() => h.timer.addShotAfterRun(1000), async);
        expect(h.state.shots, isEmpty);

        h.stopRun(async);
        expect(h.state.nothingRecorded, isTrue);
        expect(h.store.strings, isEmpty);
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
        h.press(() => h.timer.addShotAfterRun(1000), async);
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

    test('a run that follows but is refused the mic lets go of it too', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs);
        h.settings(par, async);
        h.timer.start(endsByItself: true);
        async.flushMicrotasks();
        async.elapse(lastBeep + tail + const Duration(milliseconds: 20));
        expect(h.container.read(micRefusedProvider), isFalse);

        h.source.permissionGranted = false;
        h.startRun(async);
        expect(h.container.read(micRefusedProvider), isTrue);
        expect(h.phase, TimerPhase.finished, reason: 'the last result stays');
        expect(h.state.endedByItself, isFalse);
        expect(h.state.error, isNull, reason: 'the panel says it');
        expect(h.source.startCalls, 1);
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
        h.press(() => h.timer.addShotAfterRun(1000), async);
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
