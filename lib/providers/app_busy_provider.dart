// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'playlist_player_provider.dart';
import 'timer_provider.dart';

/// A string is under way, or about to be: from the tap on START on, while it
/// waits for its start beep or runs, and in the break between two drills of
/// a playlist. The tab bar holds still for as long (see `MainShell`), and
/// nothing opens over the timer: it would cover STOP (issue #160).
final runInProgressProvider = Provider<bool>(
  (ref) =>
      ref.watch(timerProvider.select((s) => s.starting || s.inProgress)) ||
      ref.watch(playlistPlayerProvider
          .select((s) => s != null && (s.onBreak || s.launching))),
);

/// Which video exports are at work. A plain object like `ScreenWake`: an
/// export tells it from its own clean-up, which can run after the export's
/// provider is gone.
class ExportActivity {
  final _exports = <Object>{};
  final _running = ValueNotifier<bool>(false);

  ValueListenable<bool> get running => _running;

  void began(Object export) {
    _exports.add(export);
    _running.value = true;
  }

  /// From an export that never began, or has ended already, this changes
  /// nothing.
  void ended(Object export) {
    _exports.remove(export);
    _running.value = _exports.isNotEmpty;
  }
}

final exportActivityProvider =
    Provider<ExportActivity>((ref) => ExportActivity());

/// Something runs that a newcomer must not get in front of: a string, a
/// playlist on its way to the next drill, or a video export. A shared drill
/// that arrives meanwhile waits for this to end (issue #92).
final appBusyProvider = Provider<bool>((ref) {
  final exporting = ref.watch(exportActivityProvider).running;
  void changed() => ref.invalidateSelf();
  exporting.addListener(changed);
  ref.onDispose(() => exporting.removeListener(changed));
  return exporting.value || ref.watch(runInProgressProvider);
});
