// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/services.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/services/watch_link.dart';

void main() {
  testWidgets(
    'events publish immediately, dedupe ticks, retain heartbeat and dispose',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var state = TimerState.idle();
      var ready = true;
      final sent = <Map<dynamic, dynamic>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        WatchLink.channel,
        (call) async {
          if (call.method == 'state') sent.add(call.arguments as Map);
          return null;
        },
      );
      final link = WatchLink(
        read: () => state,
        start: () async {},
        stop: () async {},
        screenReady: () => ready,
        canStart: () => ready,
      );
      link.stateChanged();
      await tester.pump();
      expect(sent.length, 1);
      for (final phase in [
        TimerPhase.countdown,
        TimerPhase.running,
        TimerPhase.finished,
        TimerPhase.idle,
      ]) {
        state = state.copyWith(phase: phase);
        link.stateChanged();
        await tester.pump();
        expect(sent.last['phase'], phase.name);
      }
      final count = sent.length;
      for (var i = 0; i < 20; i++) {
        state = state.copyWith(elapsedMs: i * 50, micLevel: i / 20);
        link.stateChanged();
      }
      await tester.pump();
      expect(sent.length, count);
      state = state.copyWith(shots: [Shot(index: 0, timeMs: 1234)]);
      link.stateChanged();
      await tester.pump();
      expect(sent.last['first'], 1234);
      state = state.copyWith(shots: [Shot(index: 0, timeMs: 1200)]);
      link.stateChanged();
      await tester.pump();
      expect(sent.last['first'], 1200);
      state = state.copyWith(error: 'mic failed');
      link.stateChanged();
      await tester.pump();
      expect(sent.last['error'], 'mic failed');
      ready = false;
      link.stateChanged();
      await tester.pump();
      expect(sent.last['ready'], false);
      final beforeHeartbeat = sent.length;
      await tester.pump(const Duration(seconds: 1));
      expect(sent.length, beforeHeartbeat + 1);
      link.dispose();
      state = TimerState.idle();
      link.stateChanged();
      await tester.pump(const Duration(seconds: 2));
      expect(sent.length, beforeHeartbeat + 1);
    },
  );
  testWidgets('backgrounded phone publishes unavailable and rejects start', (
    tester,
  ) async {
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    final snapshots = <Map<Object?, Object?>>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(WatchLink.channel, (
      call,
    ) async {
      if (call.method == 'state') {
        snapshots.add(Map<Object?, Object?>.from(call.arguments as Map));
      }
      return call.method == 'ready' ? true : null;
    });
    var started = false;
    final link = WatchLink(
      read: TimerState.idle,
      start: () async {
        started = true;
      },
      stop: () async {},
      screenReady: () => true,
      canStart: () => true,
    );
    addTearDown(link.dispose);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(snapshots.last['ready'], false);
    expect(
      await _nativeCommand(tester, 'start'),
      containsPair('accepted', false),
    );
    expect(started, false);
    link.dispose();
  });

  testWidgets('STOP publishes the finished snapshot before acknowledging', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final snapshots = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      WatchLink.channel,
      (call) async {
        if (call.method == 'state') {
          snapshots.add(Map<Object?, Object?>.from(call.arguments as Map));
        }
        return call.method == 'ready' ? true : null;
      },
    );
    var state = TimerState.idle().copyWith(phase: TimerPhase.running);
    final link = WatchLink(
      read: () => state,
      start: () async => fail('STOP must not invoke start'),
      stop: () async {
        state = state.copyWith(phase: TimerPhase.finished);
      },
      screenReady: () => true,
      canStart: () => state.phase == TimerPhase.finished,
    );
    addTearDown(link.dispose);
    expect(
      await _nativeCommand(tester, 'stop'),
      containsPair('accepted', true),
    );
    expect(snapshots.single, containsPair('phase', 'finished'));
    expect(snapshots.single, containsPair('canStart', true));
    link.dispose();
  });

  testWidgets('expired native command cannot start and emits rejection', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      WatchLink.channel,
      (call) async => call.method == 'ready' ? true : null,
    );
    var starts = 0;
    final link = WatchLink(
      read: TimerState.idle,
      start: () async {
        starts++;
      },
      stop: () async {},
      screenReady: () => true,
      canStart: () => true,
    );
    addTearDown(link.dispose);
    expect(
      await _nativeCommand(tester, 'start', expired: true),
      containsPair('accepted', false),
    );
    expect(starts, 0);
    link.dispose();
  });
  testWidgets(
      'snapshots send last split, clear old results and release wake state',
      (tester) async {
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var state = TimerState.idle();
    var awake = true;
    final snapshots = <Map>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(WatchLink.channel,
        (call) async {
      if (call.method == 'state') snapshots.add(call.arguments as Map);
      return null;
    });
    final link = WatchLink(
        read: () => state,
        start: () async {},
        stop: () async {},
        screenReady: () => true,
        canStart: () => false,
        runKeepAwake: () => awake);
    try {
      Future<void> check(List<int> times, List<int> expected) async {
        state = state.copyWith(shots: [
          for (final (i, ms) in times.indexed) Shot(index: i, timeMs: ms)
        ]);
        await link.publish();
        final sent = snapshots.last;
        expect([sent['count'], sent['first'], sent['total'], sent['split']],
            expected);
        expect(sent['runKeepAwake'], awake);
      }

      await check([950], [1, 950, 950, -1]);
      await check([950, 1350, 1620], [3, 950, 1620, 270]);
      awake = false;
      await check([], [0, -1, -1, -1]);
    } finally {
      link.dispose();
    }
  });

  testWidgets(
      'an expired STOP is not replayed and does not poison the next command',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var stops = 0;
    var readyChecks = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WatchLink.channel, (call) async {
      if (call.method == 'ready') readyChecks++;
      return call.method == 'ready' ? true : null;
    });
    final link = WatchLink(
        read: () => TimerState.idle().copyWith(phase: TimerPhase.running),
        start: () async {},
        stop: () async {
          stops++;
        },
        screenReady: () => true,
        canStart: () => false);
    try {
      expect(await _nativeCommand(tester, 'stop', expired: true),
          containsPair('accepted', false));
      await tester.pump(const Duration(seconds: 2));
      expect([stops, readyChecks], [0, 0]);
      expect(
          await _nativeCommand(tester, 'stop'), containsPair('accepted', true));
      expect([stops, readyChecks], [1, 1]);
    } finally {
      link.dispose();
    }
  });
}

Future<Map<Object?, Object?>> _nativeCommand(
  WidgetTester tester,
  String action, {
  bool expired = false,
}) async {
  const codec = StandardMethodCodec();
  ByteData? reply;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    WatchLink.channel.name,
    codec.encodeMethodCall(
      MethodCall('command', {
        'action': action,
        'expires':
            DateTime.now().millisecondsSinceEpoch + (expired ? -1000 : 10000),
      }),
    ),
    (data) => reply = data,
  );
  await tester.pump();
  return Map<Object?, Object?>.from(codec.decodeEnvelope(reply!) as Map);
}
