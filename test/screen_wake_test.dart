// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/app.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/screen_wake_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/services/screen_wake.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// Who keeps the screen on (issue #90): the owner by itself in plain Dart,
/// then with the "Keep screen awake" setting fed in, then from the start of
/// the app. What a run and an export do with it is in
/// timer_notifier_test.dart and video_export_test.dart.

/// The wake lock's switch: what it was told, in order.
class _Switch {
  final calls = <bool>[];
  bool failOn = false;
  bool failOff = false;

  /// With [slow], every call waits here until the test lets it through.
  bool slow = false;
  final waiting = <Completer<void>>[];
  int _open = 0;
  int mostAtOnce = 0;

  bool get on => calls.isNotEmpty && calls.last;

  Future<void> call(bool on) async {
    _open++;
    if (_open > mostAtOnce) mostAtOnce = _open;
    try {
      if (slow) {
        final gate = Completer<void>();
        waiting.add(gate);
        await gate.future;
      }
      if (on ? failOn : failOff) throw StateError('wake lock');
      calls.add(on);
    } finally {
      _open--;
    }
  }

  /// Lets the oldest waiting call through.
  Future<void> letThrough() async {
    waiting.removeAt(0).complete();
    await pumpEventQueue();
  }
}

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the owner', () {
    late _Switch lock;
    late ScreenWake wake;

    setUp(() {
      lock = _Switch();
      wake = ScreenWake(lock.call);
    });

    test('the first hold switches the screen on, the last release off',
        () async {
      await wake.hold('run');
      expect(lock.calls, [true]);
      await wake.release('run');
      expect(lock.calls, [true, false]);
    });

    for (final (a, b) in [
      ('run', 'setting'),
      ('export', 'setting'),
      ('run', 'export'),
    ]) {
      test('$a and $b: a release by one leaves the screen on for the other',
          () async {
        await wake.hold(a);
        await wake.hold(b);
        await wake.release(a);
        expect(lock.calls, isNot(contains(false)));
        await wake.release(b);
        expect(lock.on, isFalse);

        // And the other way round.
        await wake.hold(a);
        await wake.hold(b);
        await wake.release(b);
        expect(lock.on, isTrue);
        await wake.release(a);
        expect(lock.on, isFalse);
        expect(lock.calls.where((on) => !on), hasLength(2));
      });
    }

    test('holding twice is holding once', () async {
      await wake.hold('run');
      await wake.hold('run');
      await wake.release('run');
      expect(lock.on, isFalse);
    });

    test('a release from one that holds nothing changes nothing', () async {
      await wake.release('run');
      expect(lock.calls, isEmpty);

      await wake.hold('export');
      await wake.release('run');
      await wake.release('run');
      expect(lock.calls, [true]);
    });

    test('every hold asks the switch, also for a screen that is on already',
        () async {
      await wake.hold('setting');
      await wake.hold('run');
      expect(lock.calls, [true, true]);
    });

    test('a hold that fails stops nobody, and holds until it is released',
        () async {
      lock.failOn = true;
      await wake.hold('run');
      expect(lock.calls, isEmpty);

      // The next one to ask gets the screen, for both of them.
      lock.failOn = false;
      await wake.hold('export');
      expect(lock.calls, [true]);
      await wake.release('export');
      expect(lock.calls, [true], reason: 'the first one still holds');
      await wake.release('run');
      expect(lock.calls, [true, false]);
    });

    test(
        'a hold that failed is followed by a switch-off when it lets go: '
        'nothing is known of the screen after a call that failed', () async {
      lock.failOn = true;
      await wake.hold('run');
      await wake.release('run');
      expect(lock.calls, [false]);
    });

    test(
        'a hold that fails for a screen that was on leaves it to be switched '
        'off', () async {
      await wake.hold('run');
      lock.failOn = true;
      await wake.hold('run');
      await wake.release('run');
      expect(lock.calls, [true, false]);
    });

    test('a call that fails does not stand in the way of the ones after it',
        () async {
      lock.slow = true;
      lock.failOn = true;
      final failed = wake.hold('run');
      final after = wake.hold('export');
      await pumpEventQueue();
      expect(lock.waiting, hasLength(1), reason: 'one call at a time');

      await lock.letThrough();
      lock.failOn = false;
      await lock.letThrough();
      await Future.wait([failed, after]);
      expect(lock.calls, [true]);
    });

    test(
        'a release that fails stops nobody either, and the next call makes '
        'up for it', () async {
      await wake.hold('run');
      lock.failOff = true;
      await wake.release('run');
      expect(lock.calls, [true]);

      lock.failOff = false;
      await wake.hold('export');
      await wake.release('export');
      expect(lock.calls, [true, true, false]);
    });

    test('a release that crosses a new hold never switches the screen off',
        () async {
      lock.slow = true;
      final first = wake.hold('run');
      await pumpEventQueue();
      // Both asked for while the first call is still under way.
      final released = wake.release('run');
      final second = wake.hold('export');
      await pumpEventQueue();
      expect(lock.waiting, hasLength(1), reason: 'one call at a time');

      await lock.letThrough();
      await lock.letThrough();
      await Future.wait([first, released, second]);
      expect(lock.waiting, isEmpty);
      expect(lock.calls, [true, true]);
      expect(lock.mostAtOnce, 1);
    });

    test('a hold that comes during a slow release ends with the screen on',
        () async {
      await wake.hold('run');
      lock.slow = true;
      final released = wake.release('run');
      await pumpEventQueue();
      final held = wake.hold('export');
      await pumpEventQueue();
      expect(lock.waiting, hasLength(1), reason: 'the hold waits its turn');

      await lock.letThrough();
      await lock.letThrough();
      await Future.wait([released, held]);
      expect(lock.calls, [true, false, true]);
      expect(lock.mostAtOnce, 1);
    });
  });

  group('with the "Keep screen awake" setting', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    Future<void> setting(TimerHarness h, bool on) async {
      await h.container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(keepScreenAwake: on));
      await pumpEventQueue();
    }

    test('on: the screen is held from the first read, before any run',
        () async {
      final h = TimerHarness(prefs, keepAwake: true);
      h.container.read(screenWakeProvider);
      await pumpEventQueue();
      expect(h.env.awake, isTrue);
      expect(h.env.foregroundStarts, 0, reason: 'the screen only');
      expect(h.phase, TimerPhase.idle);
    });

    test('off: the screen is left to the system', () async {
      final h = TimerHarness(prefs);
      h.container.read(screenWakeProvider);
      await pumpEventQueue();
      expect(h.env.awake, isFalse);
    });

    test('flipping the switch counts at once, both ways', () async {
      final h = TimerHarness(prefs);
      h.container.read(screenWakeProvider);
      await setting(h, true);
      expect(h.env.awake, isTrue);
      await setting(h, false);
      expect(h.env.awake, isFalse);
      await setting(h, true);
      expect(h.env.awake, isTrue);
    });

    test('"Reset settings" brings the default back: on', () async {
      final h = TimerHarness(prefs);
      h.container.read(screenWakeProvider);
      await pumpEventQueue();
      expect(h.env.awake, isFalse);
      await h.container.read(settingsProvider.notifier).reset();
      await pumpEventQueue();
      expect(h.container.read(settingsProvider).keepScreenAwake, isTrue);
      expect(h.env.awake, isTrue);
    });

    test(
        'a screen that would not stay on at first is asked for again by '
        'the next run, and kept after it', () {
      fakeAsync((async) {
        final h = TimerHarness(prefs, keepAwake: true);
        h.env.failAwakeOn = true;
        h.container.read(screenWakeProvider);
        async.flushMicrotasks();
        expect(h.env.awake, isFalse);

        h.env.failAwakeOn = false;
        h.settings((s) => s.copyWith(delayMode: DelayMode.instant), async);
        h.startRun(async);
        expect(h.phase, TimerPhase.running);
        expect(h.env.awake, isTrue);
        h.stopRun(async);
        expect(h.env.awake, isTrue, reason: 'the setting holds it');
      });
    });
  });

  group('from the start of the app', () {
    setUpAll(loadRoboto);
    // AppLocalizations caches its JSON per test; see nav_label_fit_test.
    setUp(rootBundle.clear);

    /// Pumps the whole app, as `main()` starts it, on the timer's fakes.
    Future<TimerHarness> pumpApp(
      WidgetTester tester, {
      required bool keepAwake,
    }) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360, 780) * 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final h = TimerHarness(prefs, keepAwake: keepAwake, overrides: [
        historyProvider.overrideWith(_NoHistory.new),
      ]);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: h.container,
        child: const SimpleShotTimerApp(),
      ));
      // AppLocalizations reads its JSON from the asset bundle: real I/O.
      for (var i = 0; find.text('START').evaluate().isEmpty && i < 200; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('with the setting on, the screen is held before any run',
        (tester) async {
      final h = await pumpApp(tester, keepAwake: true);
      expect(find.text('START'), findsOneWidget);
      expect(h.phase, TimerPhase.idle);
      expect(h.source.startCalls, 0);
      expect(h.env.awake, isTrue);
    });

    testWidgets('with the setting off, the screen is left to the system',
        (tester) async {
      final h = await pumpApp(tester, keepAwake: false);
      expect(find.text('START'), findsOneWidget);
      expect(h.env.awake, isFalse);
    });
  });
}
