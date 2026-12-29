// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_service.dart';
import '../services/database_service.dart';
import '../services/mic_access_service.dart';
import '../services/record_pcm_source.dart';
import '../services/settings_service.dart';
import '../services/share_sheet.dart';
import '../services/shot_detector.dart';
import '../services/timer_ports.dart';
import '../services/volume_service.dart';

/// Overridden in `main()` with what `SettingsService.openPrefs()` returns.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden in main()');
});

/// Overridden in `main()` after the SQLite database is opened.
final databaseProvider = Provider<DatabaseService>((ref) {
  throw UnimplementedError('DatabaseService must be overridden in main()');
});

final settingsServiceProvider = Provider<SettingsService>(
  (ref) => SettingsService(ref.watch(sharedPreferencesProvider)),
);

/// Overridden in `main()` with an eagerly-constructed instance. Eager so the
/// constructor's audioplayers AudioContext (an AVAudioSession `setCategory`
/// on iOS) is applied at startup — were it lazily created on the first beep,
/// it would reset the measurement-mode session mid-recording (see
/// `IosAudioSession`).
final audioServiceProvider = Provider<AudioService>((ref) {
  throw UnimplementedError('AudioService must be overridden in main()');
});

final volumeServiceProvider = Provider<VolumeService>((ref) => VolumeService());

final micAccessServiceProvider =
    Provider<MicAccessService>((ref) => MicAccessService());

// The timer depends on these ports rather than on the plugin-backed classes
// above, so tests can drive a run with fakes (see timer_notifier_test.dart).
final shotSourceProvider =
    Provider<ShotSource>((ref) => ref.watch(shotDetectorProvider));
final beepPlayerProvider =
    Provider<BeepPlayer>((ref) => ref.watch(audioServiceProvider));
final stringStoreProvider =
    Provider<StringStore>((ref) => ref.watch(databaseProvider));
final runEnvironmentProvider =
    Provider<RunEnvironment>((ref) => const PluginRunEnvironment());

/// Hands [text] to the system's share sheet: the link of a shared drill
/// (issue #92). [origin] is where on screen the request came from, which a
/// tablet hangs its sheet on. The app sends nothing itself: where the text
/// goes is up to the app the user picks there.
typedef ShareText = Future<void> Function(
  String text, {
  String? subject,
  Rect? origin,
});

/// A port like the timer's, so a test can see what would have been shared.
final shareTextProvider = Provider<ShareText>(
  (ref) => (text, {subject, origin}) => oneShareSheet(
      () => Share.share(text, subject: subject, sharePositionOrigin: origin)),
);

final shotDetectorProvider = Provider<ShotDetector>((ref) {
  final source = RecordPcmSource();
  final detector = ShotDetector(source: source, permission: source);
  ref.onDispose(detector.dispose);
  return detector;
});
