// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

/// Whether controls on [platform] are drawn the iPhone way (issue #124).
/// The same platforms as in Flutter's own `.adaptive` constructors.
bool drawsAppleControls(TargetPlatform platform) =>
    platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

/// The one question every shared control in `lib/widgets/adaptive/` asks.
extension AppleLook on BuildContext {
  bool get appleLook => drawsAppleControls(Theme.of(this).platform);
}
