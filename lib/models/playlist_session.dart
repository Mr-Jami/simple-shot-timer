// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'drill_config.dart';

/// One drill of a play-through: what the Timer tab calls it and what it
/// runs.
class PlaylistStep {
  const PlaylistStep({required this.name, required this.config});

  final String name;
  final DrillConfig config;
}

/// A playlist being played (issue #89): which one, and the place in it.
///
/// It lives apart from the timer's state, so the place survives a finished
/// result collapsing back to idle when the user leaves the Timer tab.
class PlaylistSession {
  const PlaylistSession({
    required this.playId,
    required this.playlistId,
    required this.name,
    required this.steps,
    required this.autoPlay,
    required this.breakSeconds,
    this.index = 0,
    this.stepDone = false,
    this.breakRemaining,
    this.launching = false,
  });

  /// Counts the play-throughs of an app session. A new value means PLAY was
  /// tapped, even on the playlist that was already playing.
  final int playId;

  final int playlistId;
  final String name;

  /// The playable drills, in order. Never empty.
  final List<PlaylistStep> steps;
  final bool autoPlay;
  final int breakSeconds;

  /// The place in [steps]: the drill that is running, was run last, or runs
  /// on START.
  final int index;

  /// Whether the drill at [index] has been run to its end at least once.
  /// From then on the user can move on or run it again.
  final bool stepDone;

  /// Seconds left of the break before the next drill, or null when no break
  /// is running.
  final int? breakRemaining;

  /// The drill at [index] is being started: the timer has been asked, but
  /// shows no string in progress yet (it is still getting the mic
  /// permission, the wake lock and the service). For that moment the screen
  /// holds still like during a string: no leaving the tab, no ending the
  /// playlist.
  final bool launching;

  PlaylistStep get current => steps[index];
  bool get isLast => index == steps.length - 1;
  bool get onBreak => breakRemaining != null;

  /// The drill that NEXT runs and a break leads up to: the one after
  /// [current], once that has been run. Null before then, and after the
  /// last drill.
  PlaylistStep? get upNext => stepDone && !isLast ? steps[index + 1] : null;

  /// Every drill has been run.
  bool get complete => isLast && stepDone;

  /// How many drills are behind the user.
  int get doneCount => index + (stepDone ? 1 : 0);

  /// The session at the drill [index], not yet run.
  PlaylistSession at(int index) =>
      copyWith(index: index, stepDone: false, clearBreak: true);

  PlaylistSession copyWith({
    String? name,
    List<PlaylistStep>? steps,
    bool? autoPlay,
    int? breakSeconds,
    int? index,
    bool? stepDone,
    int? breakRemaining,
    bool clearBreak = false,
    bool? launching,
  }) =>
      PlaylistSession(
        playId: playId,
        playlistId: playlistId,
        name: name ?? this.name,
        steps: steps ?? this.steps,
        autoPlay: autoPlay ?? this.autoPlay,
        breakSeconds: breakSeconds ?? this.breakSeconds,
        index: index ?? this.index,
        stepDone: stepDone ?? this.stepDone,
        breakRemaining:
            clearBreak ? null : (breakRemaining ?? this.breakRemaining),
        launching: launching ?? this.launching,
      );
}
