// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'providers/drill_inbox_provider.dart';
import 'providers/providers.dart';
import 'services/audio_service.dart';
import 'services/background_service.dart';
import 'services/database_service.dart';
import 'services/export_service.dart';
import 'services/incoming_links.dart';
import 'services/settings_service.dart';
import 'services/video/video_work_dir.dart';
import 'utils/failures.dart';
import 'utils/legal.dart';

Future<void> main() => startApp();

/// Starts the app. [overrides] replace single providers on top of the app's
/// own: the App Store preview recording
/// (integration_test/app_preview.dart) puts a script in place of the
/// microphone that way and leaves everything else as shipped.
Future<void> startApp({List<Override> overrides = const []}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before anything else listens for routes; see PlatformIncomingLinks.
  final links = PlatformIncomingLinks();
  // Phone on a bench, one hand, big buttons: portrait only. The home layout
  // is built for it and a rotated phone should not reflow mid-string.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  registerAppLicenses();
  // Register the foreground notification channel early so the first start of
  // a string doesn't pay the channel-creation latency.
  BackgroundService.init();
  final prefs = await SettingsService.openPrefs();
  final db = await DatabaseService.open();
  // Leftovers of a crash or a kill mid-import or mid-edit (work folders and
  // the photo picker's copies), and share_plus's copies of shared videos,
  // which can be large.
  try {
    await VideoWorkDir().sweep();
    await ExportService().deleteVideoShares();
  } on Exception {
    // Tried again next start.
  }
  // Eagerly constructed — see audioServiceProvider for why.
  final audio = AudioService();

  runApp(
    ProviderScope(
      observers: const [LogProviderFailures()],
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        audioServiceProvider.overrideWithValue(audio),
        incomingLinksProvider.overrideWithValue(links),
        ...overrides,
      ],
      child: const SimpleShotTimerApp(),
    ),
  );
}
