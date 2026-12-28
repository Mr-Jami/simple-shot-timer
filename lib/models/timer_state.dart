// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'enums.dart';
import 'shot.dart';

/// Why a string could not be saved, as far as it changes what the user can
/// do about it.
enum SaveFailure { storageFull, other }

class TimerState {
  const TimerState({
    required this.phase,
    required this.elapsedMs,
    required this.shots,
    required this.currentParIndex,
    required this.flashTick,
    this.micLevel = 0,
    this.delayUsedMs,
    this.savedStringId,
    this.savedAt,
    this.penaltyMs = 0,
    this.beepInaudible = false,
    this.endedByItself = false,
    this.starting = false,
    this.error,
    this.saveFailure,
  });

  factory TimerState.idle() => const TimerState(
        phase: TimerPhase.idle,
        elapsedMs: 0,
        shots: [],
        currentParIndex: 0,
        flashTick: 0,
      );

  final TimerPhase phase;

  /// The running time on screen for the cycle under way, in ms: zero until
  /// its beep is due. For showing only (see `ShownTime`); a shot's time is
  /// measured and never read from here.
  final int elapsedMs;
  final List<Shot> shots;

  /// The par cycle on screen, 1..N (1 throughout for a run without cycles),
  /// or 0 before the start beep. A new cycle is on screen from the moment
  /// its beep is due.
  final int currentParIndex;
  final double micLevel;

  /// Incremented every time a beep (start or par) becomes audible so the UI
  /// can drive a one-shot flash animation by listening for increases. Only
  /// ever goes up within an app session; the overlay ignores anything else.
  final int flashTick;

  final int? delayUsedMs;
  final int? savedStringId;

  /// When the finished string was written to history; null until it is.
  final DateTime? savedAt;

  /// The penalty the finished string was given in Review since.
  final int penaltyMs;

  /// True when the run started while the media stream was muted or at zero
  /// volume, so the start beep cannot be heard. The flash and haptic still
  /// work; the UI shows a one-line notice.
  final bool beepInaudible;

  /// True for a finished run that ended after its last beep instead of on
  /// STOP (a drill of a playlist with auto-play, issue #89). False again
  /// with the next start.
  final bool endedByItself;

  /// START was tapped, and the run does not show yet: the timer waits for
  /// the permission and the foreground service, with the screen of before
  /// still up (issue #160).
  final bool starting;

  /// Why the last start did not come about: a key of the translations.
  final String? error;

  /// Set while the finished string on screen is not in the history as it
  /// shows, because saving it, or a shot added to it, has failed.
  final SaveFailure? saveFailure;

  /// A string is under way: waiting for its start beep, or running.
  bool get inProgress =>
      phase == TimerPhase.countdown || phase == TimerPhase.running;

  int get shotCount => shots.length;
  Shot? get lastShot => shots.isEmpty ? null : shots.last;
  int? get firstShotMs => shots.isEmpty ? null : shots.first.timeMs;

  /// The total of the finished string, as History and Review have it
  /// (`TimerString.totalTimeMs`).
  int get totalMs => shots.isEmpty ? 0 : shots.last.timeMs + penaltyMs;
  int? get lastSplitMs {
    if (shots.length < 2) return null;
    return shots.last.timeMs - shots[shots.length - 2].timeMs;
  }

  /// A run that ended with nothing detected. Such a run is not written to
  /// history; it can still be saved by adding a shot by hand.
  bool get nothingRecorded =>
      phase == TimerPhase.finished && shots.isEmpty && savedStringId == null;

  /// A finished string with shots that is not in the history: its save
  /// failed, or is still under way. Until it is saved it lives on screen
  /// only, and the next start replaces it.
  bool get unsaved =>
      phase == TimerPhase.finished && shots.isNotEmpty && savedStringId == null;

  /// Shots fired in the cycle the timer is currently displaying. For non-par
  /// runs (currentParIndex always 1) this returns every shot. The home
  /// screen uses this for the running view so the time/splits restart from
  /// zero each par cycle instead of trailing the previous cycle's tail.
  List<Shot> get currentCycleShots =>
      [for (final s in shots) if (s.cycleIndex == currentParIndex) s];

  int get currentCycleShotCount => currentCycleShots.length;
  Shot? get currentCycleLastShot {
    final cs = currentCycleShots;
    return cs.isEmpty ? null : cs.last;
  }

  int? get currentCycleFirstShotMs {
    final cs = currentCycleShots;
    return cs.isEmpty ? null : cs.first.timeMs;
  }

  int? get currentCycleLastSplitMs {
    final cs = currentCycleShots;
    if (cs.length < 2) return null;
    return cs.last.timeMs - cs[cs.length - 2].timeMs;
  }

  TimerState copyWith({
    TimerPhase? phase,
    int? elapsedMs,
    List<Shot>? shots,
    int? currentParIndex,
    int? flashTick,
    double? micLevel,
    int? delayUsedMs,
    int? savedStringId,
    DateTime? savedAt,
    int? penaltyMs,
    bool? beepInaudible,
    bool? endedByItself,
    bool? starting,
    String? error,
    SaveFailure? saveFailure,
    bool clearError = false,
    bool clearSavedId = false,
    bool clearSaveFailure = false,
  }) =>
      TimerState(
        phase: phase ?? this.phase,
        elapsedMs: elapsedMs ?? this.elapsedMs,
        shots: shots ?? this.shots,
        currentParIndex: currentParIndex ?? this.currentParIndex,
        flashTick: flashTick ?? this.flashTick,
        micLevel: micLevel ?? this.micLevel,
        delayUsedMs: delayUsedMs ?? this.delayUsedMs,
        savedStringId:
            clearSavedId ? null : (savedStringId ?? this.savedStringId),
        savedAt: clearSavedId ? null : (savedAt ?? this.savedAt),
        penaltyMs: penaltyMs ?? this.penaltyMs,
        beepInaudible: beepInaudible ?? this.beepInaudible,
        endedByItself: endedByItself ?? this.endedByItself,
        starting: starting ?? this.starting,
        error: clearError ? null : (error ?? this.error),
        saveFailure:
            clearSaveFailure ? null : (saveFailure ?? this.saveFailure),
      );
}
