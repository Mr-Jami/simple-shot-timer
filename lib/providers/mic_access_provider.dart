// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// True while the microphone is refused: the last start that asked for it
/// did not get it, and it has not been allowed in the system settings since.
///
/// One state for the Timer, the mic test and auto-configure: what the user
/// allows in one place is allowed in all of them.
///
/// It starts out false, and nothing looks the permission up at launch.
/// Someone who allowed the microphone "only this time" does not have it then
/// either, but the next START asks again: there is nothing to put right.
class MicRefusedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Takes over what the system said when a start asked for the microphone,
  /// and keeps in mind that it was asked: from then on START no longer says
  /// why first (`startWithMicReason`).
  void answered({required bool allowed}) {
    state = !allowed;
    final settings = ref.read(settingsServiceProvider);
    if (!settings.micAsked) unawaited(settings.setMicAsked());
  }

  /// Looks again after the user may have been in the system settings. Asks
  /// nothing.
  Future<void> recheck() async {
    if (!state) return;
    final allowed = await ref.read(micAccessServiceProvider).isAllowed();
    if (allowed == true) state = false;
  }
}

final micRefusedProvider =
    NotifierProvider<MicRefusedNotifier, bool>(MicRefusedNotifier.new);
