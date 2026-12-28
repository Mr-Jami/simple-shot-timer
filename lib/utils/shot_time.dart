// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'slider_units.dart';

/// The latest time a typed shot can have: 999.99 s. Far past anything the
/// app times by itself (a stage ends after 200 s at most), and short enough
/// for the stat tiles of a string.
const int maxShotTimeMs = 999990;

/// A shot's time where it is typed: seconds with two decimals.
const shotTimeUnit = ScaledIntUnit(divisor: 1000, decimals: 2);

/// The typed [text] as a shot's time in ms, or null when it is no time from
/// 0 to [maxShotTimeMs]. A comma is read as a point. Only the number may
/// stand there, unless [unit] has a suffix: that may follow it.
int? parseShotTimeMs(String text, {ScaledIntUnit unit = shotTimeUnit}) {
  final ms = unit.parse(text);
  return ms == null || ms < 0 || ms > maxShotTimeMs ? null : ms;
}
