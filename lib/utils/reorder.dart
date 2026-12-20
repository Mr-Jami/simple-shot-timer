// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

/// [list] with the entry at [from] moved to [to], the position it has
/// afterwards (issue #108). [to] is pulled into the list.
///
/// Returns [list] itself when there is nothing to move: [from] is no entry
/// of it, or the entry is at [to] already. A caller can tell by `identical`
/// and save itself the write.
List<T> moved<T>(List<T> list, int from, int to) {
  if (from < 0 || from >= list.length) return list;
  final target = to.clamp(0, list.length - 1);
  if (target == from) return list;
  final next = [...list];
  next.insert(target, next.removeAt(from));
  return next;
}
