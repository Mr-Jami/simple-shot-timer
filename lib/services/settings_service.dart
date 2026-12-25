// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../models/drill_playlist.dart';
import '../models/enums.dart';

class SettingsService {
  SettingsService(this._prefs);

  final SharedPreferences _prefs;

  static const _kSensitivity = 'sensitivity_percent';
  static const _kEchoFilter = 'echo_filter_ms';
  static const _kBandEnabled = 'band_filter_enabled';
  static const _kBandLow = 'band_low_hz';
  static const _kBandHigh = 'band_high_hz';
  static const _kBeepVolume = 'beep_volume';
  static const _kAudioLatencyOffset = 'audio_latency_offset_ms';
  static const _kBeepLatencyEstimate = 'beep_latency_estimate_ms';
  static const _kDelayMode = 'delay_mode';
  static const _kFixedDelay = 'fixed_delay_ms';
  static const _kRandomMin = 'random_delay_min_ms';
  static const _kRandomMax = 'random_delay_max_ms';
  static const _kParDuration = 'par_duration_ms';
  static const _kParRepeatCount = 'par_repeat_count';
  static const _kParInterval = 'par_interval_ms';
  static const _kStageDuration = 'stage_duration_ms';
  static const _kDrillMode = 'drill_mode';
  static const _kDrillId = 'applied_drill_id';
  static const _kKeepAwake = 'keep_screen_awake';
  static const _kVisualFlash = 'visual_flash';
  static const _kHaptic = 'haptic_on_beep';
  static const _kTheme = 'theme_mode';
  static const _kHistoryCap = 'history_cap';
  static const _kLocale = 'locale_code';
  static const _kHudStyle = 'video_hud_style';
  static const _kHudCorner = 'video_hud_corner';
  static const _kHudEndCard = 'video_hud_end_card';
  static const _kHudClearOfButtons = 'video_hud_clear_of_buttons';
  static const _kExportWhole = 'video_export_whole';

  /// Saved custom drills (issue #24), one JSON list next to the settings
  /// keys. Not part of [AppSettings]; survives [reset].
  static const _kCustomDrills = 'custom_drills';

  /// Format version of [_kCustomDrills], written by [migrateDrills]. It
  /// survives [reset] with the drills, or the upgrade would run again after
  /// every reset.
  static const _kCustomDrillsVersion = 'custom_drills_version';

  /// 2: every drill carries its sensitivity (issue #68).
  static const _currentDrillsVersion = 2;

  /// Playlists of saved drills (issue #89), stored and kept like the drills
  /// themselves: one JSON list that survives [reset].
  static const _kDrillPlaylists = 'drill_playlists';

  /// What [reset] leaves in place: content the user wrote, and the version
  /// that says in which format it is stored.
  static const _keptOnReset = {
    _kCustomDrills,
    _kCustomDrillsVersion,
    _kDrillPlaylists,
  };

  /// Not a setting either: what this phone's encoder does to colours.
  static const _kEncoderColorFix = 'video_encoder_color_fix';

  /// Nor this: whether the system was ever asked for the microphone.
  static const _kMicAsked = 'mic_asked';

  AppSettings load() {
    const defaults = AppSettings();
    return AppSettings(
      sensitivityPercent: _sensitivityPercent,
      echoFilterMs: _prefs.getInt(_kEchoFilter) ?? defaults.echoFilterMs,
      bandFilterEnabled:
          _prefs.getBool(_kBandEnabled) ?? defaults.bandFilterEnabled,
      bandLowHz: _prefs.getInt(_kBandLow) ?? defaults.bandLowHz,
      bandHighHz: _prefs.getInt(_kBandHigh) ?? defaults.bandHighHz,
      beepVolume: _prefs.getDouble(_kBeepVolume) ?? defaults.beepVolume,
      audioLatencyOffsetMs:
          _prefs.getInt(_kAudioLatencyOffset) ?? defaults.audioLatencyOffsetMs,
      beepLatencyEstimateMs: _prefs.getInt(_kBeepLatencyEstimate) ??
          defaults.beepLatencyEstimateMs,
      delayMode: _readEnum(_kDelayMode, DelayMode.values, defaults.delayMode),
      fixedDelayMs: _prefs.getInt(_kFixedDelay) ?? defaults.fixedDelayMs,
      randomDelayMinMs:
          _prefs.getInt(_kRandomMin) ?? defaults.randomDelayMinMs,
      randomDelayMaxMs:
          _prefs.getInt(_kRandomMax) ?? defaults.randomDelayMaxMs,
      parDurationMs: _prefs.getInt(_kParDuration) ?? defaults.parDurationMs,
      parRepeatCount:
          _prefs.getInt(_kParRepeatCount) ?? defaults.parRepeatCount,
      parIntervalMs: _prefs.getInt(_kParInterval) ?? defaults.parIntervalMs,
      stageDurationMs:
          _prefs.getInt(_kStageDuration) ?? defaults.stageDurationMs,
      drillMode: _readEnum(_kDrillMode, DrillMode.values, defaults.drillMode),
      drillId: _prefs.getInt(_kDrillId),
      keepScreenAwake: _prefs.getBool(_kKeepAwake) ?? defaults.keepScreenAwake,
      visualFlash: _prefs.getBool(_kVisualFlash) ?? defaults.visualFlash,
      hapticOnBeep: _prefs.getBool(_kHaptic) ?? defaults.hapticOnBeep,
      themeMode: _readEnum(_kTheme, AppThemeMode.values, defaults.themeMode),
      historyCap: _prefs.getInt(_kHistoryCap) ?? defaults.historyCap,
      localeCode: _prefs.getString(_kLocale),
      hudStyle: _readEnum(_kHudStyle, HudStyle.values, defaults.hudStyle),
      hudCorner: _readEnum(_kHudCorner, HudCorner.values, defaults.hudCorner),
      hudEndCard: _prefs.getBool(_kHudEndCard) ?? defaults.hudEndCard,
      hudClearOfButtons:
          _prefs.getBool(_kHudClearOfButtons) ?? defaults.hudClearOfButtons,
      exportWholeVideo:
          _prefs.getBool(_kExportWhole) ?? defaults.exportWholeVideo,
    );
  }

  Future<void> save(AppSettings s) async {
    await Future.wait([
      _prefs.setInt(_kSensitivity, s.sensitivityPercent),
      _prefs.setInt(_kEchoFilter, s.echoFilterMs),
      _prefs.setBool(_kBandEnabled, s.bandFilterEnabled),
      _prefs.setInt(_kBandLow, s.bandLowHz),
      _prefs.setInt(_kBandHigh, s.bandHighHz),
      _prefs.setDouble(_kBeepVolume, s.beepVolume),
      _prefs.setInt(_kAudioLatencyOffset, s.audioLatencyOffsetMs),
      _prefs.setInt(_kBeepLatencyEstimate, s.beepLatencyEstimateMs),
      _prefs.setString(_kDelayMode, s.delayMode.name),
      _prefs.setInt(_kFixedDelay, s.fixedDelayMs),
      _prefs.setInt(_kRandomMin, s.randomDelayMinMs),
      _prefs.setInt(_kRandomMax, s.randomDelayMaxMs),
      _prefs.setInt(_kParDuration, s.parDurationMs),
      _prefs.setInt(_kParRepeatCount, s.parRepeatCount),
      _prefs.setInt(_kParInterval, s.parIntervalMs),
      _prefs.setInt(_kStageDuration, s.stageDurationMs),
      _prefs.setString(_kDrillMode, s.drillMode.name),
      if (s.drillId == null)
        _prefs.remove(_kDrillId)
      else
        _prefs.setInt(_kDrillId, s.drillId!),
      _prefs.setBool(_kKeepAwake, s.keepScreenAwake),
      _prefs.setBool(_kVisualFlash, s.visualFlash),
      _prefs.setBool(_kHaptic, s.hapticOnBeep),
      _prefs.setString(_kTheme, s.themeMode.name),
      _prefs.setInt(_kHistoryCap, s.historyCap),
      if (s.localeCode == null)
        _prefs.remove(_kLocale)
      else
        _prefs.setString(_kLocale, s.localeCode!),
      _prefs.setString(_kHudStyle, s.hudStyle.name),
      _prefs.setString(_kHudCorner, s.hudCorner.name),
      _prefs.setBool(_kHudEndCard, s.hudEndCard),
      _prefs.setBool(_kHudClearOfButtons, s.hudClearOfButtons),
      _prefs.setBool(_kExportWhole, s.exportWholeVideo),
    ]);
  }

  /// Whether this phone's video encoder needs the colour fix (see
  /// `ClipExporter.encoderNeedsColorFix`): found by encoding a frame once,
  /// then kept. Null until checked; a reset checks again.
  bool? get encoderColorFix => _prefs.getBool(_kEncoderColorFix);

  Future<void> setEncoderColorFix(bool value) =>
      _prefs.setBool(_kEncoderColorFix, value);

  /// Whether a start has asked the system for the microphone. Until then the
  /// Timer says why it needs it (issue #119).
  bool get micAsked => _prefs.getBool(_kMicAsked) ?? false;

  Future<void> setMicAsked() => _prefs.setBool(_kMicAsked, true);

  /// The sensitivity in use, as [load] reports it.
  int get _sensitivityPercent =>
      _prefs.getInt(_kSensitivity) ?? const AppSettings().sensitivityPercent;

  /// A drill stored without a sensitivity loads with the one in use. After
  /// [migrateDrills] that is only left for a list it could not rewrite, or
  /// one an older app version, which doesn't know the field, saved again.
  List<CustomDrill> loadDrills() => CustomDrill.decodeList(
        _prefs.getString(_kCustomDrills),
        sensitivityFallback: _sensitivityPercent,
      );

  Future<void> saveDrills(List<CustomDrill> drills) =>
      _prefs.setString(_kCustomDrills, CustomDrill.encodeList(drills));

  List<DrillPlaylist> loadPlaylists() =>
      DrillPlaylist.decodeList(_prefs.getString(_kDrillPlaylists));

  Future<void> savePlaylists(List<DrillPlaylist> playlists) => _prefs.setString(
        _kDrillPlaylists,
        DrillPlaylist.encodeList(playlists),
      );

  /// The app's preferences, with the stored drills upgraded
  /// ([migrateDrills]). `main()` gets them here and nowhere else, so no
  /// provider can read the drills before the upgrade has run.
  ///
  /// A failed upgrade doesn't keep the app from starting: the drills load
  /// as they are and the next start tries again.
  static Future<SharedPreferences> openPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      await SettingsService(prefs).migrateDrills();
    } on Exception {
      // Tried again next start.
    }
    return prefs;
  }

  /// One-time upgrade of the stored drills, run by [openPrefs] before
  /// anything reads them. Drills saved before issue #68 have no sensitivity:
  /// each gets the one in use now and keeps it from then on.
  ///
  /// The version is written last. If the app dies in between, the next start
  /// runs the upgrade again, and since it only fills in missing values that
  /// second run changes nothing.
  Future<void> migrateDrills() async {
    final version = _prefs.get(_kCustomDrillsVersion);
    if (version is int && version >= _currentDrillsVersion) return;
    final upgraded = _drillsWithSensitivity(_prefs.get(_kCustomDrills));
    if (upgraded != null) {
      // A rejected write leaves the version unset, so the next start retries.
      if (!await _prefs.setString(_kCustomDrills, upgraded)) return;
    }
    await _prefs.setInt(_kCustomDrillsVersion, _currentDrillsVersion);
  }

  /// The [stored] drill list with the sensitivity in use filled into every
  /// drill that has none, or null when there is nothing to write.
  ///
  /// Works on the decoded JSON rather than on [CustomDrill]s, so entries the
  /// decoder would skip and keys this version doesn't know stay as they are.
  /// A value that isn't a JSON list is left alone.
  String? _drillsWithSensitivity(Object? stored) {
    if (stored is! String) return null;
    final Object? list;
    try {
      list = jsonDecode(stored);
    } on FormatException {
      return null;
    }
    if (list is! List) return null;
    var changed = false;
    for (final entry in list) {
      if (entry is Map && entry[DrillConfig.sensitivityKey] is! num) {
        entry[DrillConfig.sensitivityKey] = _sensitivityPercent;
        changed = true;
      }
    }
    if (!changed) return null;
    try {
      return jsonEncode(list);
    } on JsonUnsupportedObjectError {
      // A number too large for a double decodes as infinity, which JSON
      // can't write back. Such a list stays as it is, and its drills take
      // the sensitivity in use when they load.
      return null;
    }
  }

  /// "Reset settings only": wipes every preference except the custom drills
  /// (with their format version) and the playlists, which are user-authored
  /// content like saved strings and survive a reset.
  ///
  /// With [keepHistoryCap], "Keep most recent" survives too: for a history
  /// that holds more strings than the default keeps. The next new string
  /// would cut it down to the default, and saved strings survive a reset
  /// (issue #123).
  Future<void> reset({bool keepHistoryCap = false}) async {
    for (final key in _prefs.getKeys().toList()) {
      if (_keptOnReset.contains(key)) continue;
      if (keepHistoryCap && key == _kHistoryCap) continue;
      await _prefs.remove(key);
    }
  }

  /// Part of "Delete all data and settings": removes every preference,
  /// custom drills and playlists included. Saved strings live in the
  /// database and are deleted separately. False when the platform store
  /// failed to write.
  Future<bool> clear() => _prefs.clear();

  T _readEnum<T extends Enum>(String key, List<T> values, T fallback) {
    final raw = _prefs.getString(key);
    if (raw == null) return fallback;
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return fallback;
  }
}
