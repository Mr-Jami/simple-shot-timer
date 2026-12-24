// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// The microphone permission as it stands, read without asking for it, and
/// the way to the app's page in the system settings. A start that needs the
/// microphone asks through `MicPermission` instead.
class MicAccessService {
  /// Whether the microphone is allowed. Never brings up the system's dialog.
  ///
  /// Null when that cannot be told, as always on iOS: permission_handler is
  /// built without its microphone part there. Nothing depends on it. iOS
  /// starts the app anew when the permission is changed in the settings.
  Future<bool?> isAllowed() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await Permission.microphone.isGranted;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Opens the app's page in the system settings, the only place to allow
  /// the microphone once the system no longer asks.
  Future<void> openSettings() async {
    try {
      await openAppSettings();
    } on PlatformException {
      // Nothing to recover; the panel with the button stays on screen.
    } on MissingPluginException {
      // Same.
    }
  }
}
