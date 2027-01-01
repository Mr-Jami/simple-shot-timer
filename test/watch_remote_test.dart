// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:simple_shot_timer/models/enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/services/watch_remote.dart';

void main() {
  test(
      'a stale failed start cannot stop a newer drill; failed STOP is not retried',
      () async {
    var current = true;
    var stops = 0;
    final remote = WatchRemote(
      read: TimerState.idle,
      ready: () async => current,
      start: () async {
        current = false;
        throw StateError('late failure');
      },
      stop: () async {
        stops++;
        throw StateError('save failed');
      },
    );
    expect((await remote.command('start'))['accepted'], false);
    expect(stops, 0);
    current = true;
    expect((await remote.command('stop'))['accepted'], false);
    expect(stops, 1);
  });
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
    expect((await remote.command('start'))['error'], 'watch.open');
  });
  test('countdown rejects a second start and STOP cancels it once', () async {
    var state = TimerState.idle().copyWith(phase: TimerPhase.finished);
    var starts = 0, stops = 0;
    final remote = WatchRemote(
        read: () => state,
        ready: () async => true,
        start: () async {
          starts++;
          state = state.copyWith(phase: TimerPhase.countdown);
        },
        stop: () async {
          stops++;
          state = TimerState.idle();
        });
    expect(await remote.command('start'), {'accepted': true});
    expect(await remote.command('start'),
        {'accepted': false, 'error': 'watch.invalid'});
    expect(await remote.command('stop'), {'accepted': true});
    expect([starts, stops], [1, 1]);
    expect(state.phase, TimerPhase.idle);
  });

  test('unavailable STOP and unknown commands do not touch the timer',
      () async {
    var ready = false;
    var calls = 0;
    Future<void> record() async {
      calls++;
    }

    final remote = WatchRemote(
        read: TimerState.idle,
        ready: () async => ready,
        start: record,
        stop: record);
    expect(await remote.command('stop'),
        {'accepted': false, 'error': 'watch.open'});
    ready = true;
    expect(await remote.command('restart'),
        {'accepted': false, 'error': 'watch.invalid'});
    expect(calls, 0);
  });

  test('failed starts preserve microphone errors and distinguish cancellation',
      () async {
    for (final error in [
      null,
      'mic.refused',
      'errors.startFailed',
      'errors.micStartFailed'
    ]) {
      var state = TimerState.idle();
      final remote = WatchRemote(
          read: () => state,
          ready: () async => true,
          start: () async {
            state = state.copyWith(error: error);
          },
          stop: () async {});
      expect(await remote.command('start'),
          {'accepted': false, 'error': error ?? 'watch.cancelled'});
    }
  });

  test('a throwing start cleans up once and reports failure', () async {
    var stops = 0;
    final remote = WatchRemote(
        read: TimerState.idle,
        ready: () async => true,
        start: () async => throw StateError('audio setup failed'),
        stop: () async {
          stops++;
        });
    expect(await remote.command('start'),
        {'accepted': false, 'error': 'watch.failed'});
    expect(stops, 1);
  });
}
