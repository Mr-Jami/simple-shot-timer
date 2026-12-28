// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

/// How long a share without an answer holds back the next one.
const _answerTimeout = Duration(seconds: 2);

/// Runs while the latest share holds back the next one.
Timer? _guard;

/// Runs [share], which opens the system's share sheet, unless a sheet has
/// just been opened: then it does nothing. Everything the app shares goes
/// through here, since the system shows one sheet at a time. On iOS
/// share_plus answers a second request with an error (issue #113).
///
/// The next share may go ahead once [share] is through, closed or failed,
/// and after [_answerTimeout] in any case: on iOS 26 the answer may never
/// come (fluttercommunity/plus_plugins#3631), and sharing would stay blocked
/// until the app restarts. Each share stops only its own timer, so a late
/// answer leaves the guard of a newer share alone.
Future<void> oneShareSheet(Future<void> Function() share) async {
  if (_guard?.isActive ?? false) return;
  final guard = _guard = Timer(_answerTimeout, () {});
  try {
    await share();
  } finally {
    guard.cancel();
  }
}
