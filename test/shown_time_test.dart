// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/shown_time.dart';

/// One cycle on paper, driven as the timer drives it: the beep is asked for
/// at clock time 0, and `t=0` stands there until the microphone says when
/// the beep sounded.
class _Cycle {
  _Cycle({required int expectedDelayMs}) {
    shown.begin(nowMs: 0, lagMs: expectedDelayMs);
  }

  final ShownTime shown = ShownTime();

  /// The cycle's `t=0` on the clock.
  int baseMs = 0;

  int measured(int nowMs) => nowMs - baseMs;

  int at(int nowMs) => shown.at(nowMs: nowMs, measuredMs: measured(nowMs));

  /// The microphone reports at [nowMs] that the beep sounded at [onsetMs].
  void heard({required int nowMs, required int onsetMs}) {
    shown.settle(nowMs: nowMs, movedByMs: onsetMs - baseMs);
    baseMs = onsetMs;
  }

  /// The wait for the beep ends at [nowMs] with nothing heard.
  void notHeard(int nowMs) => shown.settle(nowMs: nowMs);

  /// The shown times at the timer's 50 ms ticks from [fromMs] to [toMs].
  List<int> ticks(int fromMs, int toMs) =>
      [for (var t = fromMs; t <= toMs; t += 50) at(t)];
}

/// The steps from one tick to the next.
List<int> _steps(List<int> times) =>
    [for (var i = 1; i < times.length; i++) times[i] - times[i - 1]];

void main() {
  group('ShownTime', () {
    test('waits at zero until the beep is due, then counts with the clock', () {
      final c = _Cycle(expectedDelayMs: 240);
      expect(c.ticks(0, 200), everyElement(0));
      expect(c.at(240), 0);
      expect(c.at(250), 10);
      expect(c.at(300), 60);
      expect(c.at(450), 210);
    });

    test('a beep that sounded when it was due changes nothing', () {
      final c = _Cycle(expectedDelayMs: 240);
      expect(c.at(400), 160);
      c.heard(nowMs: 420, onsetMs: 240);
      expect(c.at(420), 180);
      expect(c.at(450), 210);
      expect(c.at(450), c.measured(450));
    });

    test(
        'a beep later than expected: the time does not step back, it runs '
        'slow until it is the measured time', () {
      // The run of issue #133: 237 ms expected, the beep sounded after
      // 280 ms and the microphone delivered it at 460 ms. Read off the
      // measured time the screen went from 0.45 to 0.18.
      final c = _Cycle(expectedDelayMs: 237);
      expect(c.at(450), 213);
      c.heard(nowMs: 460, onsetMs: 280);
      expect(c.at(460), 223, reason: 'the value stays, t=0 moved under it');

      final times = c.ticks(500, 1000);
      expect(times.first, greaterThanOrEqualTo(223));
      // 43 ms ahead, given up at a quarter of real time: 172 ms.
      expect(_steps(times).take(2), everyElement(inInclusiveRange(37, 38)));
      expect(times[3], c.measured(650), reason: 'closed 632 ms into the run');
      expect(_steps(times).skip(3), everyElement(50));
      expect(times.last, c.measured(1000));
    });

    test(
        'a beep earlier than expected: the time runs fast until it is the '
        'measured time', () {
      final c = _Cycle(expectedDelayMs: 300);
      expect(c.at(350), 50);
      c.heard(nowMs: 380, onsetMs: 200);
      expect(c.at(380), 80, reason: 'no step forward to the measured 180');

      // 100 ms behind, made up at a quarter of real time: 400 ms.
      final times = c.ticks(400, 1000);
      expect(_steps(times).take(7), everyElement(inInclusiveRange(62, 63)));
      expect(times[8], c.measured(800));
      expect(_steps(times).skip(8), everyElement(50));
    });

    test(
        'a beep that is not heard: the time makes up the wait without a '
        'jump', () {
      final c = _Cycle(expectedDelayMs: 240);
      expect(c.at(900), 660);
      c.notHeard(900);

      // t=0 stays at the request, 240 ms ahead of the screen: 960 ms.
      final times = [660, ...c.ticks(950, 2200)];
      expect(_steps(times).take(19), everyElement(inInclusiveRange(62, 63)));
      expect(times[20], 1900, reason: 'made up 1860 ms into the run');
      expect(_steps(times).skip(20), everyElement(50));
      expect(times.last, 2200);
    });

    test('never below zero, also while t=0 lies ahead', () {
      final c = _Cycle(expectedDelayMs: 0);
      // A manual offset puts t=0 after the request.
      c.baseMs = 200;
      expect(c.ticks(0, 200), everyElement(0));
      expect(c.at(260), 60);
    });

    test(
        'a new cycle starts at zero and waits again, whatever the last one '
        'had left to close', () {
      final shown = ShownTime()..begin(nowMs: 0, lagMs: 240);
      // Heard 200 ms later than expected: 200 ms to give up.
      shown.settle(nowMs: 620, movedByMs: 440);
      expect(shown.at(nowMs: 700, measuredMs: 260), 440);

      // The next beep is asked for at 800, and t=0 stands there.
      shown.begin(nowMs: 800, lagMs: 250);
      expect(shown.at(nowMs: 800, measuredMs: 0), 0);
      expect(shown.at(nowMs: 1050, measuredMs: 250), 0);
      expect(shown.at(nowMs: 1100, measuredMs: 300), 50);
    });

    test('reading twice at the same moment gives the same time', () {
      final c = _Cycle(expectedDelayMs: 100);
      c.heard(nowMs: 400, onsetMs: 300);
      final once = c.at(450);
      expect(c.at(450), once);
    });

    test(
        'whatever was expected and whenever the beep sounded, the time '
        'never goes back and ends as the measured time', () {
      // The microphone delivers a beep about 180 ms after it sounded.
      const micDelayMs = 180;
      for (var expected = 0; expected <= 700; expected += 70) {
        for (var latency = 0; latency <= 700; latency += 70) {
          final c = _Cycle(expectedDelayMs: expected);
          final heardAt = latency + micDelayMs;
          final times = <int>[];
          for (var t = 0; t <= 4000; t += 10) {
            if (t == heardAt) c.heard(nowMs: t, onsetMs: latency);
            times.add(c.at(t));
          }
          final why = 'expected $expected ms, sounded after $latency ms';
          expect(_steps(times), everyElement(greaterThanOrEqualTo(0)),
              reason: why);
          // A 10 ms read moves by 7 to 13 ms once the time is counting.
          expect(_steps(times), everyElement(lessThanOrEqualTo(13)),
              reason: why);
          expect(times.last, c.measured(4000), reason: why);
        }
      }
    });

    test('with no beep heard the time never goes back or jumps either', () {
      for (var expected = 0; expected <= 700; expected += 70) {
        final c = _Cycle(expectedDelayMs: expected);
        final times = <int>[];
        for (var t = 0; t <= 4000; t += 10) {
          if (t == 900) c.notHeard(t);
          times.add(c.at(t));
        }
        final why = 'expected $expected ms';
        expect(_steps(times), everyElement(inInclusiveRange(0, 13)),
            reason: why);
        expect(times.last, 4000, reason: why);
      }
    });
  });
}
