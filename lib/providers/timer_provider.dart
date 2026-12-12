// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/enums.dart';
import '../models/par_config.dart';
import '../models/par_schedule.dart';
import '../models/shot.dart';
import '../models/timer_state.dart';
import '../models/timer_string.dart';
import '../services/beep_constants.dart';
import '../utils/failures.dart';
import '../utils/shown_time.dart';
import 'history_provider.dart';
import 'mic_access_provider.dart';
import 'providers.dart';
import 'screen_wake_provider.dart';
import 'settings_provider.dart';
import 'string_provider.dart';

class TimerNotifier extends Notifier<TimerState> {
  final Stopwatch _clock = Stopwatch();
  Timer? _beepTimer;
  Timer? _tickTimer;
  final List<Timer> _parTimers = [];
  StreamSubscription<int>? _detectionSub;
  StreamSubscription<int>? _beepOnsetSub;
  Timer? _onsetTimeoutTimer;

  /// The cycle under way: shots are measured in it. For non-par and
  /// single-cycle runs it stays the first throughout.
  _Cycle _cycle = _Cycle(number: 1, beepRequestedMs: 0, startMs: 0);

  /// The cycle on screen: [_cycle], or the one before it until the beep that
  /// separates the two is due.
  late _Cycle _shownCycle = _cycle;

  /// Whether we're still waiting for the audible onset of the current cycle's
  /// beep. Guards against acting on a stale/duplicate onset event.
  bool _awaitingOnset = false;

  /// Latency beyond which a measured onset is treated as a spurious match
  /// (noise, a late unrelated tone) and ignored — we keep the provisional base.
  static const int _maxPlausibleLatencyMs = 700;

  /// How long to wait for an onset before giving up for this cycle and keeping
  /// the provisional (request-time + manual offset) base.
  static const int _onsetTimeoutMs = 900;

  AppSettings _snapshot = const AppSettings();
  DrillMode _runMode = DrillMode.standard;
  DelayMode _runDelayMode = DelayMode.instant;

  /// Output latency (ms) the flash and haptic are delayed by so they land on
  /// the audible beep instead of on the playback request. Seeded from the
  /// persisted estimate at start and refined by every measured onset.
  int _latencyEstimateMs = AppSettings.defaultBeepLatencyEstimateMs;
  final List<Timer> _signalTimers = [];

  /// A finished run that is not in the history: one that detected nothing,
  /// which is saved only if the user adds a shot by hand, or one whose save
  /// failed, for [saveAgain].
  TimerString? _pendingDraft;

  /// Shots added to the finished run that its row does not hold yet. Only
  /// these are written to a run that has a row, never all the shots on
  /// screen: the others may have been changed in Review by then.
  List<Shot> _added = [];

  /// Counts the runs, and goes up too when a result is dropped: a save that
  /// was begun for another result than the one on screen by now leaves the
  /// screen alone.
  int _run = 0;

  /// The run whose result is being saved; see [_saveResult].
  int? _savingRun;

  /// Where the last run stopped: the cycle it was in and the time within
  /// that cycle, as a shot at that moment would have got them. After the
  /// run "Add shot" starts from this time, and its shot goes into this
  /// cycle.
  int _stopCycle = 1;
  int _stopMs = 0;

  /// [start] and [stop] each await platform work before the phase settles,
  /// so a second tap of the same action in that window is a no-op rather
  /// than a second run or a second history row. STOP during a start is not
  /// ignored: it asks the start to cancel at its next wait.
  bool _starting = false;
  bool _stopping = false;
  bool _cancelRequested = false;
  Completer<void>? _startDone, _stopDone;

  bool get canStart =>
      !_starting &&
      !_stopping &&
      (state.phase == TimerPhase.idle || state.phase == TimerPhase.finished);

  /// What [start] was asked for; see there.
  bool _endsByItself = false;
  String? _runLabel;

  /// True from a run that ended by itself until the next run takes the
  /// wake lock and the foreground service over, or [releaseKeepAlive] lets
  /// them go.
  bool _keptAlive = false;

  /// STOP was tapped while the run was already ending by itself. It can't
  /// end the run twice, but it still counts: the run is reported as stopped
  /// by the user, so nothing follows it by itself.
  bool _stopTapped = false;

  /// How long after its last beep a run that ends by itself goes on: until
  /// the beep has sounded out and its flash and haptic have landed (they
  /// wait for the output latency), with room for a shot fired on the beep.
  static const int endTailMs = Beeps.parDurationMs + 800;

  late final void Function() _releaseCapture;

  @override
  TimerState build() {
    // Capture dependencies before disposal, when ref.read is still valid.
    final env = ref.read(runEnvironmentProvider);
    final detector = ref.read(shotSourceProvider);
    final wake = ref.read(screenWakeProvider);
    _releaseCapture = () {
      unawaited(wake.release(this));
      env.setForeground(false).catchError((_) {});
      detector.stop().catchError((_) {});
    };
    ref.onDispose(_cleanup);
    return TimerState.idle();
  }

  /// Starts a string with the current settings.
  ///
  /// The options are for a drill of a playlist (issue #89). With
  /// [endsByItself] the run ends after its last beep ([endTailMs]) instead
  /// of waiting for STOP; a drill without a last beep still runs until
  /// STOP. A run that ended that way leaves the wake lock and the
  /// foreground service in place, for a break and the drill after it: the
  /// caller starts that drill or calls [releaseKeepAlive]. [label] names the
  /// saved string.
  ///
  /// A start that cannot be made (the service or the mic will not come on)
  /// says so in [TimerState.error] and holds nothing, whatever the last run
  /// had left. Without the mic permission it is [micRefusedProvider] that
  /// says so. A screen that will not stay on is no such case: the run starts
  /// without it.
  ///
  /// Watch starts recheck [allowed] across asynchronous setup.
  Future<void> start({
    bool endsByItself = false,
    String? label,
    Future<bool> Function()? allowed,
  }) async {
    if (_starting || _stopping) return;
    _starting = true;
    _startDone = Completer<void>();
    _cancelRequested = false;
    try {
      await _start(endsByItself: endsByItself, label: label, allowed: allowed);
    } finally {
      _starting = false;
      _cancelRequested = false;
      _startDone!.complete();
      // Publish readiness after releasing the start guard, even on failure.
      state = state.copyWith(starting: false);
    }
  }

  Future<void> stop() async {
    if (_stopping) {
      _stopTapped = true;
      return _stopDone!.future;
    }
    if (_starting) {
      // The start is still waiting: for the service, or with the countdown
      // already on screen for the mic. It gives up as soon as that wait
      // returns.
      _cancelRequested = true;
      return _startDone!.future;
    }
    await _finish(byItself: false);
  }

  Future<void> _finish({required bool byItself}) async {
    _stopping = true;
    _stopDone = Completer<void>();
    _stopTapped = false;
    try {
      await _stop(byItself: byItself);
    } finally {
      _stopping = false;
      _stopDone!.complete();
      state = state.copyWith(); // The watch can start again after teardown.
    }
  }

  /// Lets go of the wake lock and the foreground service that a run which
  /// ended by itself left in place. A no-op when nothing is held, and while
  /// a start is under way: that run is taking them over, and a release now
  /// could land after it has. A start that does not come about lets go of
  /// them itself.
  Future<void> releaseKeepAlive() async {
    if (_starting) return;
    await _releaseKept();
  }

  Future<void> _releaseKept() async {
    if (!_keptAlive) return;
    _keptAlive = false;
    await _releaseEnvironment();
  }

  /// Undoes a start that was cancelled or failed part-way: no string, back
  /// to idle, flash counter kept.
  Future<void> _abortStart({String? error}) async {
    await _teardownRun();
    _pendingDraft = null;
    state = _idleKeepingCounter().copyWith(error: error);
  }

  Future<void> _start({
    required bool endsByItself,
    required String? label,
    required Future<bool> Function()? allowed,
  }) async {
    if (state.phase != TimerPhase.idle && state.phase != TimerPhase.finished) {
      return;
    }
    // What the last start reported is over. A start that fails the same way
    // a second time has to be seen, and heard, to have failed again.
    state = state.copyWith(starting: true, clearError: true);
    if (allowed != null && !await allowed()) return;
    final settings = ref.read(settingsProvider);
    final detector = ref.read(shotSourceProvider);
    final micAllowed = await detector.hasPermission();
    ref.read(micRefusedProvider.notifier).answered(allowed: micAllowed);
    if (!micAllowed) {
      // No run follows that would take over what the last one left held.
      await _releaseKept();
      state = state.copyWith(endedByItself: false);
      return;
    }

    // Whatever "Keep screen awake" says: a screen that dims in the middle of
    // a string helps nobody. The setting is about the time between strings
    // (see screenWakeProvider). A screen that will not stay on does not
    // stop the run: the timer works without it.
    await ref.read(screenWakeProvider).hold(this);
    final env = ref.read(runEnvironmentProvider);
    try {
      // A run that ended by itself left the service running, and this run
      // takes it over as it is. Asking for it once more would also ask once
      // more for a notification permission that was refused: a system
      // prompt in the middle of a playlist, with the next drill waiting
      // behind it.
      if (!_keptAlive) await env.setForeground(true);
    } catch (error, stack) {
      logFailure('Starting the foreground service', error, stack);
      // Like a mic that will not start, only earlier: nothing of this run
      // has shown, so the last result stays on screen. Nothing stays held
      // either: the screen this run had just taken goes back. (Nothing was
      // kept from the last run, or the service would not have been asked.)
      await _releaseEnvironment();
      state = state.copyWith(error: 'errors.startFailed', endedByItself: false);
      return;
    }
    // From here on this run holds the wake lock and the service.
    _keptAlive = false;
    if ((allowed != null && !await allowed()) || _cancelRequested) {
      // Called off before anything of this run showed: a playlist ended
      // while its next drill was starting. The last result stays as it is.
      await _releaseEnvironment();
      return;
    }

    _endsByItself = endsByItself;
    _runLabel = label;
    _run++;
    _added = [];
    _snapshot = settings;
    _runMode = settings.drillMode;
    _runDelayMode = settings.delayMode;
    _latencyEstimateMs = settings.beepLatencyEstimateMs;
    _pendingDraft = null;
    final delayMs = _computeDelayMs(settings);

    // Reset clock but leave it stopped. We delay starting it until after the
    // native mic stream is ready, so the Timer(delayMs) below and the on-screen
    // countdown both measure from the same t=0.
    _clock
      ..stop()
      ..reset();

    // Show the countdown view immediately for instant feedback. elapsedMs stays
    // at 0 (clock not running yet), so the display reads the full delayMs until
    // the clock actually starts a few hundred ms later.
    // Carry the flash counter over: it only has to increase within the app
    // session, and dropping it to zero would read as a beep to the overlay.
    state = TimerState.idle().copyWith(
      phase: delayMs > 0 ? TimerPhase.countdown : TimerPhase.running,
      delayUsedMs: delayMs,
      flashTick: state.flashTick,
      clearError: true,
      clearSavedId: true,
    );
    // Not awaited: the countdown must be on screen in the same frame as the
    // tap, and the check only decides whether a one-line notice is shown.
    unawaited(_checkBeepAudible());

    // Subscribe to detections first so the stream is ready when the beep fires.
    _detectionSub = detector.events.listen(_onDetection);
    // And to beep-onset events, so we can rebase t=0 onto the audible beep.
    _beepOnsetSub = detector.beepOnsetEvents.listen(_onBeepOnset);
    try {
      await detector.start(
        clock: _clock,
        threshold: settings.detectionThreshold,
        echoFilterMs: settings.echoFilterMs,
        // Only blank during the countdown; the detector's notch filter
        // handles the beep itself, so shots fired during/right after the
        // beep still register.
        blankingMs: delayMs,
        bandFilterEnabled: settings.bandFilterEnabled,
        bandLowHz: settings.bandLowHz,
        bandHighHz: settings.bandHighHz,
      );
    } catch (error, stack) {
      logFailure('Starting the microphone', error, stack);
      // A mic that will not start must not leave a countdown with no beep
      // coming and no way out.
      await _abortStart(error: 'errors.micStartFailed');
      return;
    }
    if ((allowed != null && !await allowed()) || _cancelRequested) {
      await _abortStart();
      return;
    }

    // Async setup complete. Start the clock and schedule the beep so the user
    // experiences exactly delayMs of countdown.
    _clock.start();
    _startTick();

    if (delayMs == 0) {
      await _fireStartBeep(silent: false);
      if (_cancelRequested) await _abortStart();
    } else {
      _beepTimer = Timer(
        Duration(milliseconds: delayMs),
        () => _fireStartBeep(silent: false),
      );
    }
  }

  Future<void> _stop({required bool byItself}) async {
    if (state.phase != TimerPhase.countdown &&
        state.phase != TimerPhase.running) {
      return;
    }
    // Read before the mic is let go: that takes a moment, and the clock
    // runs on until it is done.
    _stopCycle = _cycle.number;
    _stopMs = math.max(0, _clock.elapsedMilliseconds - _cycle.startMs);
    await _teardownRun(keepAlive: byItself);

    final shots = List<Shot>.from(state.shots);
    if (shots.isEmpty && state.phase == TimerPhase.countdown) {
      // Stopped before the start beep fired — discard.
      state = _idleKeepingCounter();
      return;
    }

    final settings = _snapshot;
    final pars = switch (_runMode) {
      DrillMode.par when settings.parDurationMs > 0 => [
          ParConfig(enabled: true, durationMs: settings.parDurationMs),
        ],
      DrillMode.stage when settings.stageDurationMs > 0 => [
          ParConfig(enabled: true, durationMs: settings.stageDurationMs),
        ],
      _ => const <ParConfig>[],
    };
    final draft = TimerString(
      createdAt: DateTime.now(),
      drillMode: _runMode,
      delayMode: _runDelayMode,
      delayUsedMs: state.delayUsedMs ?? 0,
      pars: pars,
      shots: shots,
      label: _runLabel,
      // Capture par-mode structure so the review screen can reconstruct the
      // exact drill the user ran (par duration, repeats, interval).
      parRepeatCount: _runMode == DrillMode.par ? settings.parRepeatCount : null,
      parIntervalMs: _runMode == DrillMode.par ? settings.parIntervalMs : null,
    );

    if (shots.isEmpty) {
      // Nothing to review and nothing worth a history row. Keep the draft so
      // "Add shot" from the finished view can still save it.
      _pendingDraft = draft;
      state = state.copyWith(
        phase: TimerPhase.finished,
        shots: const [],
        clearSavedId: true,
        endedByItself: byItself && !_stopTapped,
      );
      return;
    }

    try {
      final saved = await ref
          .read(stringStoreProvider)
          .insertString(draft, historyCap: settings.historyCap);
      state = state.copyWith(
        phase: TimerPhase.finished,
        shots: saved.shots,
        savedStringId: saved.id,
        savedAt: saved.createdAt,
        endedByItself: byItself && !_stopTapped,
      );
      ref.invalidate(historyProvider);
    } catch (error, stack) {
      // Keep the result on screen, for [saveAgain].
      _pendingDraft = draft;
      state = state.copyWith(
        phase: TimerPhase.finished,
        shots: shots,
        clearSavedId: true,
        endedByItself: byItself && !_stopTapped,
        saveFailure: _saveFailed(error, stack),
      );
    }
  }

  void reset() {
    // Finished runs already stopped capture. Do not race a new start.
    if (_starting || _stopping) return;
    _run++;
    _added = [];
    if (state.inProgress) {
      _cleanup();
    } else {
      unawaited(_releaseKept());
    }
    _pendingDraft = null;
    state = _idleKeepingCounter();
  }

  /// Drops the reason why a start failed, once the Timer tab was left. The
  /// result of a run stays, for whoever comes back to it (issue #160).
  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }

  /// The saved string [id] was deleted, in History or in Review. A result
  /// that shows it goes with it.
  void stringDeleted(int id) {
    if (state.phase == TimerPhase.finished && state.savedStringId == id) {
      reset();
    }
  }

  /// Back to idle when a run is over, to make room for a drill that a
  /// playlist has just loaded. A no-op while a string is in progress. A
  /// result that is not in the history as it shows stays too: it is held
  /// nowhere else (issue #120).
  void resetIfFinished() {
    if (state.unsaved || _added.isNotEmpty) return;
    if (state.phase == TimerPhase.finished) {
      reset();
    } else {
      clearError();
    }
  }

  TimerState _idleKeepingCounter() =>
      TimerState.idle().copyWith(flashTick: state.flashTick);

  /// The time at which the last run stopped, in ms: on STOP, or where a run
  /// that ends by itself ended. Counted within its cycle, as a shot's time
  /// is.
  int get stopTimeMs => _stopMs;

  /// Adds a shot at the time of the call, for one the microphone did not
  /// hear. Only while a string runs: the shot is saved with the string on
  /// STOP. Once the run is over a shot needs a time from the shooter, see
  /// [addShotAfterRun].
  Future<void> addManualShot() async {
    if (state.phase != TimerPhase.running) return;
    final shot = Shot(
      index: state.shots.length,
      timeMs: math.max(0, _clock.elapsedMilliseconds - _cycle.startMs),
      manual: true,
      cycleIndex: _cycle.number,
    );
    state = state.copyWith(shots: [...state.shots, shot]);
  }

  /// Adds a shot at [timeMs] to the run that has ended, and saves it. The
  /// time is the shooter's: the app has none to give once the run is over
  /// (issue #118). The shot goes into the cycle the run stopped in, which
  /// is the cycle [stopTimeMs] counts in, and into its place by time.
  ///
  /// False if that run is no longer there to add it to.
  Future<bool> addShotAfterRun(int timeMs) async {
    if (state.phase != TimerPhase.finished) return false;
    final shot = Shot(
      stringId: state.savedStringId,
      index: state.shots.length,
      timeMs: timeMs,
      manual: true,
      cycleIndex: _stopCycle,
    );
    _added.add(shot);
    state = state.copyWith(shots: orderedShots([...state.shots, shot]));
    await _saveResult();
    return true;
  }

  /// Tries once more to save the finished string on screen, as it is: no
  /// shot is added (issue #120). Only after a save that failed.
  Future<void> saveAgain() async {
    if (state.saveFailure != null) await _saveResult();
  }

  /// What the history holds of a string by now: it was changed in Review.
  /// The result follows it, in its shots and its penalty, together with a
  /// shot that was added here and is still not saved.
  void showHeld(TimerString held) {
    if (held.id != state.savedStringId || state.phase != TimerPhase.finished) {
      return;
    }
    state = state.copyWith(
      shots: orderedShots([...held.shots, ..._added]),
      penaltyMs: held.penaltyMs,
    );
  }

  /// Saves what the history does not hold of the finished run: the run, if
  /// it has no row yet, and after that the shots in [_added]. A save that
  /// fails sets [TimerState.saveFailure].
  Future<void> _saveResult() async {
    // One at a time: the save under way takes along what was added since.
    if (_savingRun == _run) return;
    final run = _savingRun = _run;
    final store = ref.read(stringStoreProvider);
    try {
      if (_pendingDraft case final draft?) {
        final added = _added.length;
        final saved = await store.insertString(
          draft.copyWith(shots: state.shots),
          // As it is set now: the string may have waited for this while
          // "Keep most recent" was changed.
          historyCap: ref.read(settingsProvider).historyCap,
        );
        ref.invalidate(historyProvider);
        // The row exists, the screen has moved on.
        if (run != _run) return;
        // The row is known before anything else can fail, or the next try
        // would add a second one.
        _pendingDraft = null;
        _added.removeRange(0, added);
        state = state.copyWith(
          shots: orderedShots([...saved.shots, ..._added]),
          savedStringId: saved.id,
          savedAt: saved.createdAt,
        );
      }
      while (_added.isNotEmpty) {
        final id = state.savedStringId!;
        final added = [..._added];
        final held = await store.addShots(id, added);
        ref.invalidate(historyProvider);
        // Review keeps what it has read of a string.
        ref.invalidate(stringByIdProvider(id));
        if (run != _run) return;
        _added.removeRange(0, added.length);
        state = state.copyWith(shots: orderedShots([...held, ..._added]));
      }
      state = state.copyWith(clearSaveFailure: true);
    } catch (error, stack) {
      final failure = _saveFailed(error, stack);
      if (run == _run) state = state.copyWith(saveFailure: failure);
    } finally {
      if (_savingRun == run) _savingRun = null;
    }
  }

  SaveFailure _saveFailed(Object error, StackTrace stack) {
    logFailure('Saving a string', error, stack);
    return isStorageFull(error) ? SaveFailure.storageFull : SaveFailure.other;
  }

  Future<void> deleteShot(int index) async {
    if (index < 0 || index >= state.shots.length) return;
    final updated = [
      for (var i = 0; i < state.shots.length; i++)
        if (i != index) state.shots[i],
    ];
    final reindexed = [
      for (var i = 0; i < updated.length; i++)
        updated[i].copyWith(index: i),
    ];
    state = state.copyWith(shots: reindexed);
    if (state.phase == TimerPhase.finished && state.savedStringId != null) {
      await ref
          .read(stringStoreProvider)
          .replaceShots(state.savedStringId!, reindexed);
      ref.invalidate(historyProvider);
    }
  }

  Future<void> updateNotes(String notes) async {
    final id = state.savedStringId;
    if (id == null) return;
    await ref.read(stringStoreProvider).updateStringMeta(id, notes: notes);
    ref.invalidate(historyProvider);
  }

  Future<void> updateLabel(String label) async {
    final id = state.savedStringId;
    if (id == null) return;
    await ref.read(stringStoreProvider).updateStringMeta(id, label: label);
    ref.invalidate(historyProvider);
  }

  Future<void> updatePenalty(int penaltyMs) async {
    final id = state.savedStringId;
    if (id == null) return;
    await ref
        .read(stringStoreProvider)
        .updateStringMeta(id, penaltyMs: penaltyMs);
    ref.invalidate(historyProvider);
  }

  /// Visible for testing — pure delay computation.
  static int computeDelay(AppSettings s, {math.Random? rng}) =>
      _computeDelayMs(s, rng: rng);

  static int _computeDelayMs(AppSettings s, {math.Random? rng}) {
    switch (s.delayMode) {
      case DelayMode.instant:
        return 0;
      // Held to what the sliders allow. They are the only way in for a
      // typed value, but a stored one can be anything: a random span above
      // 2^32 ms makes nextInt throw, and a drill with it would fail on
      // every start.
      case DelayMode.fixed:
        return s.fixedDelayMs.clamp(0, AppSettings.delayMaxMs);
      case DelayMode.random:
        final min = s.randomDelayMinMs.clamp(0, AppSettings.delayMaxMs);
        final max = s.randomDelayMaxMs.clamp(min, AppSettings.delayMaxMs);
        if (max == min) return min;
        final r = (rng ?? math.Random()).nextInt(max - min + 1);
        return min + r;
    }
  }

  Future<void> _fireStartBeep({required bool silent}) async {
    _beginCycle(1);
    state = state.copyWith(phase: TimerPhase.running);
    if (!silent) {
      await _playStartBeep();
      _scheduleSignals();
    }
    _schedulePars();
    _startTick();
  }

  /// The flash and the haptic are the beep's visual and tactile twins. Both
  /// are delayed by the current output-latency estimate so all three land on
  /// the same instant; the acoustic onset keeps the estimate honest.
  void _scheduleSignals() {
    _signalTimers.add(
      Timer(Duration(milliseconds: _latencyEstimateMs), () {
        if (state.phase != TimerPhase.running &&
            state.phase != TimerPhase.countdown) {
          return;
        }
        state = state.copyWith(flashTick: state.flashTick + 1);
        unawaited(_maybeHaptic());
      }),
    );
  }

  /// Exponential moving average of the output latency: 70% history, 30% new
  /// sample, so two or three strings converge on a phone and output route
  /// without one odd reading dragging the estimate around.
  static int blendLatency(int estimateMs, int measuredMs) =>
      (0.7 * estimateMs + 0.3 * measuredMs).round();

  Future<void> _checkBeepAudible() async {
    final audible = await ref.read(volumeServiceProvider).isMediaAudible();
    if (audible != false) return;
    if (state.phase != TimerPhase.countdown &&
        state.phase != TimerPhase.running) {
      return;
    }
    state = state.copyWith(beepInaudible: true);
  }

  /// Marks the start of a new par cycle: shot timestamps read from 0 again,
  /// and so does the time on screen.
  ///
  /// The base starts *provisional* — anchored to the playback request time plus
  /// the manual offset — and is rebased onto the audible beep by [_onBeepOnset]
  /// once the detector hears it.
  ///
  /// The time on screen does not count from the request: it waits at zero for
  /// as long as the beep is expected to take, which is what the flash and the
  /// haptic wait for too (see [_scheduleSignals]). A manual offset is the
  /// user's own word on that delay, for output the microphone cannot hear
  /// (Bluetooth): the beep is then expected where the base already stands,
  /// and the time counts from there with no further wait.
  ///
  /// Until the beep is due the cycle before stays on screen and goes on
  /// counting. The first cycle has none before it and is shown at once.
  void _beginCycle(int number) {
    final requestedMs = _clock.elapsedMilliseconds;
    final offsetMs = _snapshot.audioLatencyOffsetMs;
    final cycle = _cycle = _Cycle(
      number: number,
      beepRequestedMs: requestedMs,
      startMs: requestedMs + offsetMs,
    );
    cycle.shown.begin(lagMs: offsetMs > 0 ? 0 : _latencyEstimateMs);
    _armOnsetDetection();
    if (number == 1) {
      _show(cycle);
    } else {
      _signalTimers.add(Timer(
        Duration(milliseconds: offsetMs > 0 ? offsetMs : _latencyEstimateMs),
        () => _show(cycle),
      ));
    }
  }

  /// Puts [cycle] on screen: its number, its shots and its time.
  void _show(_Cycle cycle) {
    _shownCycle = cycle;
    state = state.copyWith(elapsedMs: 0, currentParIndex: cycle.number);
  }

  /// Arms acoustic beep-onset detection for the cycle just started, with a
  /// timeout that falls back to the provisional base if no onset is heard
  /// (e.g. beep muted, or output route the mic can't pick up).
  void _armOnsetDetection() {
    _awaitingOnset = true;
    final detector = ref.read(shotSourceProvider);
    detector.armBeepDetection();
    _onsetTimeoutTimer?.cancel();
    _onsetTimeoutTimer = Timer(
      const Duration(milliseconds: _onsetTimeoutMs),
      () {
        _endOnsetWait();
        ref.read(shotSourceProvider).cancelBeepDetection();
      },
    );
  }

  /// The wait for the current cycle's beep is over: it was heard, and `t=0`
  /// has moved [movedByMs] later, or it was not and `t=0` stays where it is.
  /// From here the time on screen closes in on the measured one.
  void _endOnsetWait({int movedByMs = 0}) {
    _awaitingOnset = false;
    _onsetTimeoutTimer?.cancel();
    _cycle.shown
        .settle(nowMs: _clock.elapsedMilliseconds, movedByMs: movedByMs);
  }

  /// Rebases the current cycle's `t=0` onto the moment the beep became audible.
  /// Already-recorded shots in this cycle are shifted by the same correction so
  /// nothing reads inconsistently. The time on screen is not set here: it
  /// keeps its value and closes in on the new base (see [ShownTime]).
  void _onBeepOnset(int onsetMs) {
    if (!_awaitingOnset) return;
    final result = calibrateBase(
      requestMs: _cycle.beepRequestedMs,
      onsetMs: onsetMs,
      manualOffsetMs: _snapshot.audioLatencyOffsetMs,
      maxPlausibleLatencyMs: _maxPlausibleLatencyMs,
    );
    if (result == null) {
      _endOnsetWait(); // implausible — keep the provisional base
      return;
    }

    _latencyEstimateMs = blendLatency(_latencyEstimateMs, result.latencyMs);

    final delta = result.newBaseMs - _cycle.startMs;
    _cycle.startMs = result.newBaseMs;
    _endOnsetWait(movedByMs: delta);
    if (delta == 0) return;
    final adjusted = [
      for (final s in state.shots)
        if (s.cycleIndex == _cycle.number)
          s.copyWith(timeMs: math.max(0, s.timeMs - delta))
        else
          s,
    ];
    state = state.copyWith(shots: adjusted);
  }

  /// Pure latency-calibration math (visible for testing). Given when the beep
  /// was requested and when it was actually heard, returns the corrected base
  /// (audible onset + manual offset), or null when the measured latency is out
  /// of the plausible range and should be discarded.
  static ({int newBaseMs, int latencyMs})? calibrateBase({
    required int requestMs,
    required int onsetMs,
    required int manualOffsetMs,
    required int maxPlausibleLatencyMs,
  }) {
    final latencyMs = onsetMs - requestMs;
    if (latencyMs < 0 || latencyMs > maxPlausibleLatencyMs) return null;
    return (newBaseMs: onsetMs + manualOffsetMs, latencyMs: latencyMs);
  }

  void _schedulePars() {
    final totalCycles = _runMode == DrillMode.par
        ? _snapshot.parRepeatCount.clamp(1, AppSettings.parRepeatMax)
        : 1;
    final intervalMs = _snapshot.parIntervalMs;
    final events = computeParSchedule(_snapshot, _runMode);
    if (_endsByItself && events.isNotEmpty) {
      // The schedule ends on the drill's last beep. Cancelled with the par
      // timers, so STOP before it leaves nothing behind.
      _parTimers.add(Timer(
        Duration(milliseconds: events.last.timeMs + endTailMs),
        () {
          if (!_starting && !_stopping) unawaited(_finish(byItself: true));
        },
      ));
    }
    for (final event in events) {
      _parTimers.add(Timer(Duration(milliseconds: event.timeMs), () {
        // Reset the cycle clock at every cycle boundary. With interval > 0
        // that's the explicit START beep; with interval == 0 the END beep
        // of cycle K doubles as the start of cycle K+1.
        if (event.kind == ParBeepKind.start) {
          _beginCycle(event.cycle);
        } else if (event.kind == ParBeepKind.end &&
            intervalMs <= 0 &&
            event.cycle < totalCycles) {
          _beginCycle(event.cycle + 1);
        }
        if (event.kind == ParBeepKind.start) {
          _playStartBeep();
        } else {
          _playParBeep();
        }
        _scheduleSignals();
      }));
    }
  }

  Future<void> _playStartBeep() async {
    final audio = ref.read(beepPlayerProvider);
    unawaited(audio.playStartBeep(volume: _snapshot.beepVolume));
  }

  Future<void> _playParBeep() async {
    final audio = ref.read(beepPlayerProvider);
    unawaited(audio.playParBeep(volume: _snapshot.beepVolume));
  }

  Future<void> _maybeHaptic() async {
    if (!_snapshot.hapticOnBeep) return;
    await ref.read(runEnvironmentProvider).vibrate();
  }

  void _startTick() {
    _tickTimer?.cancel();
    final detector = ref.read(shotSourceProvider);
    _tickTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (state.phase != TimerPhase.running &&
          state.phase != TimerPhase.countdown) {
        return;
      }
      state = state.copyWith(
        // Nothing counts before the start beep: there is no cycle yet
        // whose time could be shown, and the countdown only needs the mic
        // level.
        elapsedMs: state.phase == TimerPhase.running
            ? _shownCycle.shownMsAt(_clock.elapsedMilliseconds)
            : null,
        micLevel: detector.lastPeak,
      );
    });
  }

  void _onDetection(int clockMs) {
    if (state.phase != TimerPhase.running) return;
    final shotMs = clockMs - _cycle.startMs;
    if (shotMs < 0) return;
    final shot = Shot(
      index: state.shots.length,
      timeMs: shotMs,
      cycleIndex: _cycle.number,
    );
    state = state.copyWith(shots: [...state.shots, shot]);
  }

  /// Ends everything a run has going. With [keepAlive], for a run that
  /// ended by itself, the wake lock and the foreground service stay as they
  /// are (see [start]).
  Future<void> _teardownRun({bool keepAlive = false}) async {
    _beepTimer?.cancel();
    _beepTimer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
    _onsetTimeoutTimer?.cancel();
    _onsetTimeoutTimer = null;
    _awaitingOnset = false;
    for (final t in _parTimers) {
      t.cancel();
    }
    _parTimers.clear();
    _cancelSignalTimers();
    if (_latencyEstimateMs != _snapshot.beepLatencyEstimateMs) {
      // Persist what this run learned about the output route, once.
      unawaited(ref.read(settingsProvider.notifier).update(
        (c) => c.copyWith(beepLatencyEstimateMs: _latencyEstimateMs),
      ));
    }
    // Not awaited: nothing depends on the cancel completing, and a broadcast
    // subscription's cancel future resolves outside the caller's zone.
    unawaited(_detectionSub?.cancel());
    _detectionSub = null;
    unawaited(_beepOnsetSub?.cancel());
    _beepOnsetSub = null;
    await ref.read(shotSourceProvider).stop();
    _clock.stop();
    _keptAlive = keepAlive;
    if (!keepAlive) await _releaseEnvironment();
  }

  /// Lets go of the run's hold on the screen and of the service, each on
  /// its own: one that will not go must not keep the other held. The screen
  /// stays on if an export or "Keep screen awake" holds it too. Neither
  /// failure goes further (the screen's release never throws, the service's
  /// is caught here): there is nothing the user could do about it, and a
  /// run that is ending still has its string to save.
  Future<void> _releaseEnvironment() async {
    await ref.read(screenWakeProvider).release(this);
    try {
      await ref.read(runEnvironmentProvider).setForeground(false);
    } catch (_) {
      // See above.
    }
  }

  void _cancelSignalTimers() {
    for (final t in _signalTimers) {
      t.cancel();
    }
    _signalTimers.clear();
  }

  void _cleanup() {
    _beepTimer?.cancel();
    _tickTimer?.cancel();
    _onsetTimeoutTimer?.cancel();
    _onsetTimeoutTimer = null;
    _awaitingOnset = false;
    for (final t in _parTimers) {
      t.cancel();
    }
    _parTimers.clear();
    _cancelSignalTimers();
    _detectionSub?.cancel();
    _detectionSub = null;
    _beepOnsetSub?.cancel();
    _beepOnsetSub = null;
    _clock
      ..stop()
      ..reset();
    _keptAlive = false;
    _releaseCapture();
  }
}

/// One par cycle, or the whole of a run without any, from its beep on. All
/// times are of the run's clock.
class _Cycle {
  _Cycle({
    required this.number,
    required this.beepRequestedMs,
    required this.startMs,
  });

  /// 1..N.
  final int number;

  /// When the playback of its beep was requested: the reference the measured
  /// onset latency is computed against.
  final int beepRequestedMs;

  /// Its `t=0`. Shot timestamps are measured from here, so each cycle reads
  /// from 0. Initially provisional (the request plus the manual offset); once
  /// the detector reports the *audible* beep onset it is rebased onto that,
  /// correcting for audio output latency (issue #18).
  int startMs;

  /// Its time on screen. It follows the measured time without the step back
  /// that the rebase of [startMs] would give it (issue #133).
  final ShownTime shown = ShownTime();

  int shownMsAt(int nowMs) =>
      shown.at(nowMs: nowMs, measuredMs: nowMs - startMs);
}

final timerProvider = NotifierProvider<TimerNotifier, TimerState>(
  TimerNotifier.new,
);
