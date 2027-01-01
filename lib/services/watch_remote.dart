// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import '../models/enums.dart';
import '../models/timer_state.dart';

class WatchRemote {
  WatchRemote(
      {required this.read,
      required this.start,
      required this.stop,
      required this.ready});
  final TimerState Function() read;
  final Future<void> Function() start, stop;
  final Future<bool> Function() ready;

  Future<Map<String, Object>> command(String action) async {
    if (!await ready()) {
      return {'accepted': false, 'error': 'watch.open'};
    }
    try {
      if (action == 'start' &&
          (read().phase == TimerPhase.idle ||
              read().phase == TimerPhase.finished)) {
        await start();
        final accepted = read().phase == TimerPhase.countdown ||
            read().phase == TimerPhase.running;
        return {
          'accepted': accepted,
          if (!accepted) 'error': read().error ?? 'watch.cancelled'
        };
      }
      if (action == 'stop') {
        await stop();
        return {'accepted': true};
      }
      return {'accepted': false, 'error': 'watch.invalid'};
    } catch (_) {
      // A late exception must not stop another run or replay a failed STOP.
      if (action == 'start' && await ready()) {
        try {
          await stop();
        } catch (_) {
          // Report the original failure even when cleanup also fails.
        }
      }
      return {'accepted': false, 'error': 'watch.failed'};
    }
  }
}
