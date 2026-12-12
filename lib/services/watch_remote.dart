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
      return {
        'accepted': false,
        'error': 'Open Shot Timer app on iPhone.'
      };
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
          if (!accepted)
            'error': read().error ?? 'Start cancelled. Check iPhone.'
        };
      }
      if (action == 'stop') {
        await stop();
        return {'accepted': true};
      }
      return {'accepted': false, 'error': 'Timer busy or invalid command.'};
    } catch (_) {
      await stop();
      return {'accepted': false, 'error': 'Timer failed. Check iPhone.'};
    }
  }
}
