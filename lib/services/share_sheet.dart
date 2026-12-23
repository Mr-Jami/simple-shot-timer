// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

var _open = false;

/// Runs [share], which opens the system's share sheet, unless a sheet is
/// open already: then it does nothing. Everything the app shares goes
/// through here, since the system shows one sheet at a time. On iOS
/// share_plus answers a second request with an error (issue #113).
///
/// A sheet counts as open until [share] is through, closed or failed.
Future<void> oneShareSheet(Future<void> Function() share) async {
  if (_open) return;
  _open = true;
  try {
    await share();
  } finally {
    _open = false;
  }
}
