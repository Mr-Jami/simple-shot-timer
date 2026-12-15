// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/screen_wake.dart';
import 'providers.dart';
import 'settings_provider.dart';

/// Who keeps the screen on: the timer for a run, an export while it works,
/// and the "Keep screen awake" setting for as long as it is on (issue #90).
///
/// The setting is fed in here. It counts from the first read, which the app
/// makes as it starts (see `SimpleShotTimerApp`), and at once when the
/// switch is flipped. Switched off during a run or an export, it shows when
/// that has let go. The app only has a say over the screen while it is in
/// front: behind another app, or with the phone locked by hand, the system
/// goes by its own timeout.
final screenWakeProvider = Provider<ScreenWake>((ref) {
  final wake = ScreenWake(ref.watch(runEnvironmentProvider).setKeepAwake);
  final setting = Object();
  ref.listen<bool>(
    settingsProvider.select((s) => s.keepScreenAwake),
    (_, on) => unawaited(on ? wake.hold(setting) : wake.release(setting)),
    fireImmediately: true,
  );
  return wake;
});
