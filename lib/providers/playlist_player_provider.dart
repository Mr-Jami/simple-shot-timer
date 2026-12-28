// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../models/drill_playlist.dart';
import '../models/enums.dart';
import '../models/playlist_session.dart';
import '../models/timer_state.dart';
import 'custom_drills_provider.dart';
import 'drill_playlists_provider.dart';
import 'settings_provider.dart';
import 'timer_provider.dart';

/// Plays a playlist (issue #89): keeps the place in it, loads each drill
/// into the settings and, with auto-play, counts down the break and starts
/// the next drill. Null while no playlist is playing.
///
/// The timer knows nothing of playlists. This notifier starts its runs and
/// watches how they end: a run that ended by itself moves on, one the user
/// stopped waits for NEXT or the repeat button. That is also all there is to
/// "STOP pauses auto-play": whatever the user starts next plays on from
/// there.
///
/// A playlist plays for as long as the timer is set to its current drill.
/// Loading another drill, even one with the same values (issue #112),
/// changing a drill setting, or changing which drills the playlist runs ends
/// it, the same way the active drill chip goes away. A new name, break or
/// auto-play setting is taken over instead.
class PlaylistPlayer extends Notifier<PlaylistSession?> {
  Timer? _breakTimer;
  int _plays = 0;

  /// Set while this notifier changes its place and loads that drill. The
  /// settings listener fires inside the load, and [_sync] must not judge
  /// the place against settings that are only half way there.
  bool _moving = false;

  /// A run is being started. The timer takes a moment (permission, wake
  /// lock, service) before it reports a string in progress; a second tap
  /// in that moment must not move on once more. The session says the same
  /// to the screen ([PlaylistSession.launching]); this one also holds after
  /// the session is gone.
  bool _launching = false;

  @override
  PlaylistSession? build() {
    ref.onDispose(_cancelBreakTimer);
    ref.listen(timerProvider, _onTimer);
    ref.listen(
      settingsProvider.select((s) => (DrillConfig.fromSettings(s), s.drillId)),
      (_, __) => _sync(),
    );
    ref.listen(drillPlaylistsProvider, (_, __) => _sync());
    ref.listen(customDrillsProvider, (_, __) => _sync());
    return null;
  }

  TimerNotifier get _timer => ref.read(timerProvider.notifier);

  bool get _busy => _launching || ref.read(timerProvider).inProgress;

  List<CustomDrill> _stepsOf(DrillPlaylist playlist) =>
      playlist.playableFrom(ref.read(customDrillsProvider));

  /// Starts playing [playlist] at its first drill: loads that drill, and
  /// START runs it. False when there is nothing to play, or a string is in
  /// progress.
  bool play(DrillPlaylist playlist) {
    if (_busy) return false;
    final steps = _stepsOf(playlist);
    if (steps.isEmpty) return false;
    _stopBreak();
    // Of another drill, it would pass for one of the playlist.
    _timer.resetIfFinished();
    _moveTo(PlaylistSession(
      playId: ++_plays,
      playlistId: playlist.id,
      name: playlist.name,
      steps: steps,
      autoPlay: playlist.autoPlay,
      breakSeconds: playlist.breakSeconds,
    ));
    return true;
  }

  /// START and the repeat button: runs the current drill.
  Future<void> start() async {
    final s = state;
    if (s == null || _busy) return;
    await _run(s);
  }

  /// NEXT: moves on to the next drill and runs it. During a break that
  /// skips the rest of it.
  Future<void> startNext() async {
    final s = state;
    if (s == null || s.isLast || _busy) return;
    await _run(_moveTo(s.at(s.index + 1)));
  }

  /// START OVER: back to the first drill, and runs it.
  Future<void> startOver() async {
    final s = state;
    if (s == null || _busy) return;
    await _run(_moveTo(s.at(0).copyWith(ran: const {})));
  }

  /// A tap on the mark of a drill (issue #160): goes to the drill at [index],
  /// ahead or back, and loads it. START runs it: nothing starts by itself,
  /// also not under auto-play, and a break that was running is over.
  void goTo(int index) {
    final s = state;
    if (s == null || _busy || index < 0 || index >= s.steps.length) return;
    if (index == s.index && !s.stepDone) return;
    _stopBreak();
    _timer.resetIfFinished();
    _moveTo(s.at(index));
  }

  /// STOP during a break: the next drill no longer starts by itself, and
  /// what was held for it is let go (see [_stopBreak]).
  void stopBreak() {
    if (state?.onBreak == true) _stopBreak();
  }

  /// Leaves the playlist. The drill it loaded last stays in the settings. A
  /// drill that is still being started is called off with it: nothing may
  /// run on that the playlist bar no longer shows.
  void end() {
    if (state == null) return;
    if (_launching) unawaited(_timer.stop());
    _stopBreak();
    state = null;
  }

  Future<void> _run(PlaylistSession s) async {
    // No release here: what the last drill left held for the break passes
    // to this run.
    _cancelBreak();
    _setLaunching(true);
    try {
      await _timer.start(
        endsByItself: s.autoPlay,
        label: '${s.name} · ${s.current.name}',
      );
    } catch (_) {
      // The timer says so itself when it cannot start a run, and lets go
      // of everything then. This is for an error it did not see coming:
      // what the last drill left held for this one must not stay held for
      // a drill that is not running. A no-op if the run did get going. The
      // error goes on to whoever asked, since nothing here can explain it.
      await _timer.releaseKeepAlive();
      rethrow;
    } finally {
      _setLaunching(false);
    }
  }

  void _setLaunching(bool launching) {
    _launching = launching;
    final s = state;
    if (s != null && s.launching != launching) {
      state = s.copyWith(launching: launching);
    }
  }

  PlaylistSession _moveTo(PlaylistSession session) {
    _cancelBreakTimer();
    _moving = true;
    try {
      state = session;
      unawaited(
        ref.read(settingsProvider.notifier).applyDrill(session.current),
      );
    } finally {
      _moving = false;
    }
    return session;
  }

  void _onTimer(TimerState? previous, TimerState next) {
    final ranBefore = previous?.inProgress ?? false;
    if (!ranBefore || next.phase != TimerPhase.finished) return;
    final s = state?.afterRun();
    state = s;
    if (s != null &&
        next.endedByItself &&
        s.autoPlay &&
        !s.isLast &&
        !next.unsaved) {
      _startBreak(s);
    } else {
      // Nothing follows by itself: the last drill, a playlist that ended or
      // lost its auto-play while its drill was running, or a string that
      // could not be saved. The next start would drop that string, so the
      // playlist waits, as after STOP, and the user can save it first.
      unawaited(_timer.releaseKeepAlive());
    }
  }

  void _startBreak(PlaylistSession s) {
    _cancelBreakTimer();
    if (s.breakSeconds <= 0) {
      // In a turn of its own: this is called from inside the timer's stop,
      // and until that has returned the timer takes no start.
      _breakTimer = Timer(Duration.zero, startNext);
      return;
    }
    state = s.copyWith(breakRemaining: s.breakSeconds);
    _breakTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = state;
      final left = (now?.breakRemaining ?? 0) - 1;
      if (now == null || left <= 0) {
        _cancelBreakTimer();
        startNext();
      } else {
        state = now.copyWith(breakRemaining: left);
      }
    });
  }

  void _cancelBreakTimer() {
    _breakTimer?.cancel();
    _breakTimer = null;
  }

  void _cancelBreak() {
    _cancelBreakTimer();
    if (state?.onBreak == true) state = state?.copyWith(clearBreak: true);
  }

  /// Ends a break, running or about to, and lets go of what the last drill
  /// left held for it.
  void _stopBreak() {
    _cancelBreak();
    unawaited(_timer.releaseKeepAlive());
  }

  /// Checks the session against what is stored now; see the class comment.
  void _sync() {
    final s = state;
    if (s == null || _moving) return;
    final playlist = _stored(s.playlistId);
    final steps = playlist == null ? const <CustomDrill>[] : _stepsOf(playlist);
    final settings = ref.read(settingsProvider);
    if (playlist == null ||
        !_sameDrills(steps, s.steps) ||
        settings.drillId != s.current.id ||
        DrillConfig.fromSettings(settings) != s.current.config) {
      end();
      return;
    }
    state = s.copyWith(
      name: playlist.name,
      steps: steps,
      autoPlay: playlist.autoPlay,
      breakSeconds: playlist.breakSeconds,
    );
    // A break only runs under auto-play.
    if (!playlist.autoPlay) stopBreak();
  }

  /// The playlist as it is stored now, read from the list itself.
  ///
  /// [_sync] runs inside the list's change notice, before the providers
  /// derived from the list are told. `drillPlaylistProvider`, which the
  /// playlist's page watches while it is open, would still answer with the
  /// playlist as it was before the change.
  DrillPlaylist? _stored(int id) {
    for (final p in ref.read(drillPlaylistsProvider)) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Whether [a] and [b] run the same drills in the same order. A drill that
  /// only got a new name is still the same one.
  static bool _sameDrills(List<CustomDrill> a, List<CustomDrill> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].config != b[i].config) return false;
    }
    return true;
  }
}

final playlistPlayerProvider =
    NotifierProvider<PlaylistPlayer, PlaylistSession?>(PlaylistPlayer.new);
