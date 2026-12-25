// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_state.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';
import 'package:simple_shot_timer/services/mic_access_service.dart';
import 'package:simple_shot_timer/services/timer_ports.dart';
import 'package:simple_shot_timer/services/volume_service.dart';

// Fakes behind the timer's four ports and a harness around them, shared by
// the tests that drive whole runs.

class FakeShotSource implements ShotSource {
  int startCalls = 0;
  int stopCalls = 0;

  /// How long the mic takes to come up; zero completes at once.
  Duration startDelay = Duration.zero;
  bool failStart = false;

  /// How long letting go of the mic takes. In real time: the clock of a run
  /// is a real stopwatch, which fake time does not move.
  Duration stopTakes = Duration.zero;
  final _events = StreamController<int>.broadcast();
  final _onsets = StreamController<int>.broadcast();

  /// A shot heard [clockMs] into the run.
  void fire(int clockMs) => _events.add(clockMs);

  /// The beep heard: it sounded [clockMs] into the run.
  void hearBeep(int clockMs) => _onsets.add(clockMs);

  /// How long the permission check takes; zero answers at once. It is the
  /// one wait every start has, so until it is over the timer reports no
  /// string in progress.
  Duration permissionDelay = Duration.zero;

  /// Makes the check itself fail: an error the timer has no answer to.
  bool failPermission = false;

  /// What the system answers, and how often it was asked.
  bool permissionGranted = true;
  int permissionChecks = 0;

  @override
  Future<bool> hasPermission() async {
    permissionChecks++;
    if (permissionDelay > Duration.zero) await Future.delayed(permissionDelay);
    if (failPermission) throw StateError('no activity');
    return permissionGranted;
  }

  @override
  Stream<int> get events => _events.stream;
  @override
  Stream<int> get beepOnsetEvents => _onsets.stream;
  @override
  double get lastPeak => 0;
  @override
  Future<void> start({
    required Stopwatch clock,
    required double threshold,
    required int echoFilterMs,
    int blankingMs = 0,
    bool bandFilterEnabled = false,
    int bandLowHz = 0,
    int bandHighHz = 0,
  }) async {
    startCalls++;
    if (startDelay > Duration.zero) await Future.delayed(startDelay);
    if (failStart) throw StateError('mic busy');
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    if (stopTakes > Duration.zero) sleep(stopTakes);
  }

  @override
  void armBeepDetection() {}
  @override
  void cancelBeepDetection() {}
}

class FakeBeepPlayer implements BeepPlayer {
  int startBeeps = 0;
  int parBeeps = 0;
  @override
  Future<void> playStartBeep({required double volume}) async => startBeeps++;
  @override
  Future<void> playParBeep({required double volume}) async => parBeeps++;
}

class FakeEnvironment implements RunEnvironment {
  int vibrations = 0;

  /// Whether the wake lock and the foreground service are held right now.
  bool awake = false;
  bool foreground = false;

  /// How often the foreground service was started.
  int foregroundStarts = 0;

  /// How long the foreground service takes to start; zero is at once.
  /// Until it has, the timer reports no string in progress.
  Duration foregroundDelay = Duration.zero;

  /// Make the wake lock refuse to come on or to go, or the service refuse
  /// to start.
  bool failAwakeOn = false;
  bool failAwakeOff = false;
  bool failForegroundOn = false;

  @override
  Future<void> setKeepAwake(bool on) async {
    if (on ? failAwakeOn : failAwakeOff) throw StateError('wake lock');
    awake = on;
  }

  @override
  Future<void> setForeground(bool on) async {
    if (on) {
      foregroundStarts++;
      if (foregroundDelay > Duration.zero) {
        await Future.delayed(foregroundDelay);
      }
      if (failForegroundOn) throw StateError('service');
    }
    foreground = on;
  }

  @override
  Future<void> vibrate() async => vibrations++;
}

class MemoryStore implements StringStore {
  final List<TimerString> strings = [];
  Duration insertDelay = Duration.zero;
  Duration addDelay = Duration.zero;
  bool failInserts = false;

  /// A saved string takes no other shots.
  bool failReplaces = false;

  /// What a failing write throws.
  Object failure = StateError('disk full');

  /// How many strings the last insert was told to keep.
  int? lastCap;
  int _nextId = 0;

  @override
  Future<TimerString> insertString(
    TimerString s, {
    required int historyCap,
  }) async {
    if (insertDelay > Duration.zero) await Future.delayed(insertDelay);
    if (failInserts) throw failure;
    lastCap = historyCap;
    final id = ++_nextId;
    final saved = s.copyWith(
      id: id,
      shots: [
        for (var i = 0; i < s.shots.length; i++)
          s.shots[i].copyWith(id: 100 * id + i, stringId: id, index: i),
      ],
    );
    strings.add(saved);
    return saved;
  }

  @override
  Future<List<Shot>> addShots(int stringId, List<Shot> added) async {
    if (addDelay > Duration.zero) await Future.delayed(addDelay);
    final held = strings.firstWhere((s) => s.id == stringId).shots;
    await replaceShots(stringId, orderedShots([
      ...held,
      for (final shot in added) shot.copyWith(stringId: stringId),
    ]));
    return strings.firstWhere((s) => s.id == stringId).shots;
  }

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) async {
    if (failReplaces) throw failure;
    final i = strings.indexWhere((s) => s.id == stringId);
    strings[i] = strings[i].copyWith(shots: List.of(shots));
  }

  @override
  Future<void> updateStringMeta(
    int id, {
    String? label,
    String? notes,
    int? penaltyMs,
  }) async {}
}

/// The microphone permission in the system settings.
class FakeMicAccess implements MicAccessService {
  FakeMicAccess({this.allowed = true});

  /// Null: the platform cannot say.
  bool? allowed;

  /// How long looking it up takes; zero answers at once.
  Duration lookupTakes = Duration.zero;
  int settingsOpened = 0;

  @override
  Future<bool?> isAllowed() async {
    if (lookupTakes > Duration.zero) await Future.delayed(lookupTakes);
    return allowed;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

class AudibleVolume extends VolumeService {
  @override
  Future<bool?> isMediaAudible() async => true;
}

/// A provider container with the fakes behind the timer's ports. Each
/// harness has its own fakes, so a test starts from zero.
///
/// [keepAwake] is the "Keep screen awake" setting. It is off unless a test
/// is about it, so that [FakeEnvironment.awake] shows what a run itself
/// holds: with the setting on, the screen stays on between runs too.
class TimerHarness {
  TimerHarness(
    SharedPreferences prefs, {
    bool keepAwake = false,
    List<Override> overrides = const [],
  }) {
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      shotSourceProvider.overrideWithValue(source),
      beepPlayerProvider.overrideWithValue(beeps),
      stringStoreProvider.overrideWithValue(store),
      runEnvironmentProvider.overrideWithValue(env),
      micAccessServiceProvider.overrideWithValue(micAccess),
      volumeServiceProvider.overrideWithValue(AudibleVolume()),
      ...overrides,
    ]);
    container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(keepScreenAwake: keepAwake));
  }

  final source = FakeShotSource();
  final beeps = FakeBeepPlayer();
  final store = MemoryStore();
  final env = FakeEnvironment();
  final micAccess = FakeMicAccess();
  late final ProviderContainer container;

  TimerNotifier get timer => container.read(timerProvider.notifier);
  TimerState get state => container.read(timerProvider);
  TimerPhase get phase => state.phase;
  int get flashTick => state.flashTick;

  void settings(AppSettings Function(AppSettings) update, FakeAsync async) {
    container.read(settingsProvider.notifier).update(update);
    async.flushMicrotasks();
  }

  /// Taps a button and lets what it started settle.
  void press(Future<void> Function() button, FakeAsync async) {
    button();
    async.flushMicrotasks();
    async.elapse(const Duration(milliseconds: 10));
  }

  /// Instant-start run: START, then let setup and the start beep land.
  void startRun(FakeAsync async) => press(timer.start, async);

  void stopRun(FakeAsync async) => press(timer.stop, async);
}
