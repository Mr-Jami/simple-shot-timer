// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'custom_drill.dart';

/// A playlist being played (issue #89): which one, and the place in it.
///
/// It lives apart from the timer's state, so the place survives a finished
/// result that goes, as one does with its string deleted.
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
    this.ran = const {},
    this.breakRemaining,
    this.launching = false,
  });

  /// Counts the play-throughs of an app session. A new value means PLAY was
  /// tapped, even on the playlist that was already playing.
  final int playId;

  final int playlistId;
  final String name;

  /// The playable drills, in order. Never empty.
  final List<CustomDrill> steps;
  final bool autoPlay;
  final int breakSeconds;

  /// The place in [steps]: the drill that is running, was run last, or runs
  /// on START.
  final int index;

  /// Whether the drill at [index] has been run to its end since the playlist
  /// got to it. From then on the user can move on or run it again.
  final bool stepDone;

  /// The places in [steps] whose drill has been run to its end in this pass
  /// through the playlist. Drills that were jumped over are not in it (issue
  /// #160).
  final Set<int> ran;

  /// Seconds left of the break before the next drill, or null when no break
  /// is running.
  final int? breakRemaining;

  /// The drill at [index] is being started: the timer has been asked, but
  /// shows no string in progress yet (it is still getting the mic
  /// permission, the wake lock and the service). For that moment the screen
  /// holds still like during a string: no leaving the tab, no ending the
  /// playlist.
  final bool launching;

  CustomDrill get current => steps[index];
  bool get isLast => index == steps.length - 1;
  bool get onBreak => breakRemaining != null;

  /// The drill that NEXT runs and a break leads up to: the one after
  /// [current], once that has been run. Null before then, and after the
  /// last drill.
  CustomDrill? get upNext => stepDone && !isLast ? steps[index + 1] : null;

  /// The end of the playlist: its last drill has been run.
  bool get complete => isLast && stepDone;

  /// The place the user is at: of the drill that is running or runs next,
  /// or past the last one once the playlist is [complete].
  int get place => index + (stepDone ? 1 : 0);

  /// The session at the drill [index], waiting for START.
  PlaylistSession at(int index) =>
      copyWith(index: index, stepDone: false, clearBreak: true);

  /// The session with the drill at [index] run to its end.
  PlaylistSession afterRun() => copyWith(stepDone: true, ran: {...ran, index});

  PlaylistSession copyWith({
    String? name,
    List<CustomDrill>? steps,
    bool? autoPlay,
    int? breakSeconds,
    int? index,
    bool? stepDone,
    Set<int>? ran,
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
        ran: ran ?? this.ran,
        breakRemaining:
            clearBreak ? null : (breakRemaining ?? this.breakRemaining),
        launching: launching ?? this.launching,
      );
}
