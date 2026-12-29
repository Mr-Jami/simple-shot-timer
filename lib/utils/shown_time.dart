// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

/// The time on screen while a string runs: it waits at zero, then counts
/// without a step.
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
///  - [settle] takes the move of `t=0` out of the lag, so the number does not
///    move while `t=0` moves under it.
///  - From then on [at] lets the number run a little fast or slow until the
///    lag is gone, never in one step.
///
/// Only the number on screen is read from here. A shot's time is the measured
/// one.
class ShownTime {
  /// The share of real time the shown time gains or loses while a lag is
  /// closed. At a quarter, a 50 ms step of the running number becomes 37 or
  /// 62 ms, which the eye does not pick out, and a lag of 0.25 s is gone
  /// within a second.
  static const double _slew = 0.25;

  /// How far the shown time trails the measured one when the lag starts to
  /// close, in ms. Below zero it is ahead: the beep sounded later than
  /// expected.
  int _lagMs = 0;

  /// The clock time from which the lag is closed. Null while the timer still
  /// waits to hear the beep: the lag then stands for a correction that is
  /// yet to come.
  int? _settledAtMs;

  /// A cycle begins: the shown time waits [lagMs] behind the measured one.
  void begin({required int lagMs}) {
    _lagMs = lagMs;
    _settledAtMs = null;
  }

  /// The wait for the beep is over at clock time [nowMs], once per cycle. If
  /// the beep was heard, `t=0` has just moved [movedByMs] later, and the
  /// measured time is lower by as much: the lag gives that up, so the shown
  /// time does not move. What is left of the lag is closed from here on.
  void settle({required int nowMs, int movedByMs = 0}) {
    _lagMs -= movedByMs;
    _settledAtMs = nowMs;
  }

  /// The shown time at clock time [nowMs], when [measuredMs] have passed
  /// since `t=0` as it stands now. Never below zero, and never lower than
  /// at an earlier moment of the same cycle.
  int at({required int nowMs, required int measuredMs}) {
    var lagMs = _lagMs.toDouble();
    final settledAtMs = _settledAtMs;
    if (settledAtMs != null) {
      final closedMs = _slew * math.max(0, nowMs - settledAtMs);
      lagMs = lagMs > 0
          ? math.max(0.0, lagMs - closedMs)
          : math.min(0.0, lagMs + closedMs);
    }
    return math.max(0, (measuredMs - lagMs).floor());
  }
}
