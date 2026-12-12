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
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(WatchLink.channel, (call) async {
      if (call.method == 'state') sent.add(call.arguments as Map);
      return null;
    });
    final link = WatchLink(
        read: () => state,
        start: () async {},
        stop: () async {},
        screenReady: () => ready,
        canStart: () => ready);
    link.stateChanged();
    await tester.pump();
    expect(sent.length, 1);
    for (final phase in [
      TimerPhase.countdown,
      TimerPhase.running,
      TimerPhase.finished,
      TimerPhase.idle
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
  });
  testWidgets('expired native command cannot start and emits rejection',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        WatchLink.channel,
        (call) async => call.method == 'ready' ? true : null);
    var starts = 0;
    final link = WatchLink(
        read: TimerState.idle,
        start: () async {
          starts++;
        },
        stop: () async {},
        screenReady: () => true,
        canStart: () => true);
    const codec = StandardMethodCodec();
    ByteData? reply;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        WatchLink.channel.name,
        codec.encodeMethodCall(MethodCall('command', {
          'action': 'start',
          'expires': DateTime.now().millisecondsSinceEpoch - 1000,
        })), (data) {
      reply = data;
    });
    await tester.pump();
    expect(codec.decodeEnvelope(reply!)['accepted'], false);
    expect(starts, 0);
    link.dispose();
  });
}
