// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/timer_string.dart';
import 'providers.dart';

/// A deleted string that Undo can still bring back.
class _Deleted {
  _Deleted(this.id, this.taken);

  final int id;

  /// What the database held of the string, once it has let go of it.
  final Future<TimerString?> taken;
}

class HistoryNotifier extends AsyncNotifier<List<TimerString>> {
  /// The strings deleted here. No read shows one of them again: a read
  /// that began before its delete reached the database still holds it, and
  /// would put a row back that has just been swiped away. An id is never
  /// given twice, so one leaves this set only when its delete failed or
  /// Undo brought the string back.
  final _gone = <int>{};

  /// The string deleted last, until an Undo, the next delete, Clear all or
  /// a [prune].
  _Deleted? _undoable;

  @override
  Future<List<TimerString>> build() async {
    final all = await ref.read(databaseProvider).listStrings();
    return [
      for (final s in all)
        if (!_gone.contains(s.id)) s,
    ];
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(build);
  }

  /// Deletes the string [id], for [restore] to bring back.
  ///
  /// The string is out of the list before this returns, and with no loading
  /// state in between: a row that was swiped away has to be gone in the
  /// frame its swipe ends, and the list keeps its place. The database
  /// follows. If the delete fails this throws, and the string is back in
  /// the list.
  Future<void> delete(int id) async {
    // Up to the first await this runs within the call.
    _gone.add(id);
    final shown = state.valueOrNull;
    if (shown != null) {
      state = AsyncData([
        for (final s in shown)
          if (s.id != id) s,
      ]);
    }
    final deleted = _Deleted(id, ref.read(databaseProvider).takeString(id));
    _undoable = deleted;
    try {
      await deleted.taken;
    } catch (_) {
      _gone.remove(id);
      ref.invalidateSelf();
      rethrow;
    }
    // Read again, quietly: with a string gone, an older one may have come
    // into the list's reach.
    ref.invalidateSelf();
  }

  /// Undo: brings back the string [id] as the database held it, if it is
  /// the one deleted last and Clear all has not run since. Otherwise
  /// nothing happens. If the string cannot be saved again this throws, and
  /// the string stays deleted.
  Future<void> restore(int id) async {
    final deleted = _undoable;
    if (deleted == null || deleted.id != id) return;
    final TimerString? string;
    try {
      // Undo can be tapped before the delete is through. Waiting for it
      // puts the string back after it, never before.
      string = await deleted.taken;
    } catch (_) {
      // The delete failed: [delete] has shown the string again.
      return;
    }
    // Asked again, with nothing awaited from here to the write: Clear all
    // or another delete may have come in the meantime.
    if (string == null || !identical(_undoable, deleted)) return;
    _undoable = null;
    await ref.read(databaseProvider).restoreString(string);
    _gone.remove(id);
    ref.invalidateSelf();
  }

  Future<void> deleteAll() async {
    // No string deleted before this comes back after it.
    _undoable = null;
    await ref.read(databaseProvider).deleteAll();
    await refresh();
  }

  /// How many of the saved strings a history of [cap] strings has no room
  /// for: what [prune] would delete. Counted in the database, since the
  /// list here holds the newest strings only.
  Future<int> countAbove(int cap) async {
    final saved = await ref.read(databaseProvider).countStrings();
    return saved > cap ? saved - cap : 0;
  }

  /// Deletes the oldest strings until [cap] are left: "Keep most recent"
  /// set below the number of saved strings (issue #123). The list keeps
  /// showing while it is read again.
  Future<void> prune(int cap) async {
    // No string deleted before this comes back after it: it may be older
    // than every string that stays, and would be one too many.
    _undoable = null;
    await ref.read(databaseProvider).pruneToCap(cap);
    ref.invalidateSelf();
  }
}

final historyProvider =
    AsyncNotifierProvider<HistoryNotifier, List<TimerString>>(
  HistoryNotifier.new,
  name: 'History', // for the log
);
