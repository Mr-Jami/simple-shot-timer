// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:simple_shot_timer/models/enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/services/watch_remote.dart';

void main() {
  test('ack only after successful start; failures remain rejected', () async {
    var state = TimerState.idle();
    final remote = WatchRemote(
        read: () => state,
        start: () async {
          state = state.copyWith(phase: TimerPhase.running);
        },
        stop: () async {},
        ready: () async => true);
    expect((await remote.command('start'))['accepted'], true);
    expect((await remote.command('start'))['accepted'], false);
    final failed = WatchRemote(
        read: TimerState.idle,
        start: () async {},
        stop: () async {},
        ready: () async => true);
    expect((await failed.command('start'))['accepted'], false);
  });
  test('foreground is required before invoking start', () async {
    var calls = 0;
    final remote = WatchRemote(
        read: TimerState.idle,
        start: () async {
          calls++;
        },
        stop: () async {},
        ready: () async => false);
    expect((await remote.command('start'))['accepted'], false);
    expect(calls, 0);
    expect((await remote.command('start'))['error'],
        'Open Shot Timer app on iPhone.');
  });
}
