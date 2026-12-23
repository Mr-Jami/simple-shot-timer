// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

/// The time on screen while a string runs. It never steps.
///
/// A cycle's `t=0` is the moment its beep can be heard, and the timer learns
/// that moment only afterwards: the microphone delivers the beep a while
/// after it sounded (issue #18). Until then `t=0` stands at the moment the
/// beep was asked for, which is earlier by the delay of the speaker. A number
/// that read the measured time as it is would count before the beep and drop
/// back by that delay once the beep is heard (issue #133).
///
/// So the shown time trails the measured one by a lag:
///  - [begin] sets the lag to the delay the timer expects. The number stays
///    at 0.00 until the beep should sound.
///  - [settle] takes the move of `t=0` out of the lag. The number stays where
///    it is while `t=0` moves under it.
///  - After that [at] closes what is left of the lag by letting the number
///    run a little fast or slow ([maxSlew]), never in one step.
///
/// Only the number on screen is read from here. A shot's time is the measured
/// one.
class ShownTime {
  /// The share of real time the shown time gains or loses while it closes a
  /// lag. At a quarter, a 50 ms step of the running number becomes 37 or
  /// 62 ms, which the eye does not pick out, and a lag of 0.25 s is gone
  /// within a second.
  static const double maxSlew = 0.25;

  /// How far the shown time trails the measured one, in ms. Below zero it is
  /// ahead: the beep sounded later than expected.
  double _lagMs = 0;

  /// False while the timer still waits to hear the beep: the lag stands for
  /// a correction that is yet to come, so it is not closed.
  bool _settled = true;

  /// The clock time up to which the lag has been closed.
  int _closedUntilMs = 0;

  /// A cycle begins at clock time [nowMs]: the shown time waits [lagMs]
  /// behind the measured one.
  void begin({required int nowMs, required int lagMs}) {
    _lagMs = lagMs.toDouble();
    _settled = false;
    _closedUntilMs = nowMs;
  }

  /// The wait for the beep is over at clock time [nowMs]. If it was heard,
  /// `t=0` has just moved [movedByMs] later, and the measured time is lower
  /// by as much: the lag gives that up, so the shown time does not move.
  /// What is left of the lag is closed from here on.
  void settle({required int nowMs, int movedByMs = 0}) {
    _lagMs -= movedByMs;
    _settled = true;
    _closedUntilMs = nowMs;
  }

  /// The shown time at clock time [nowMs], when the measured time is
  /// [measuredMs]. Never below zero, and never lower than at an earlier
  /// call in the same cycle.
  int at({required int nowMs, required int measuredMs}) {
    if (_settled) {
      final step = maxSlew * math.max(0, nowMs - _closedUntilMs);
      _lagMs = _lagMs > 0
          ? math.max(0.0, _lagMs - step)
          : math.min(0.0, _lagMs + step);
      _closedUntilMs = nowMs;
    }
    return math.max(0, (measuredMs - _lagMs).floor());
  }
}
