// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'enums.dart';

class AppSettings {
  const AppSettings({
    this.sensitivityPercent = 15,
    this.echoFilterMs = 80,
    this.bandFilterEnabled = true,
    this.bandLowHz = 300,
    this.bandHighHz = 6000,
    this.beepVolume = 0.9,
    this.audioLatencyOffsetMs = 0,
    this.beepLatencyEstimateMs = defaultBeepLatencyEstimateMs,
    this.delayMode = DelayMode.random,
    this.fixedDelayMs = 2000,
    this.randomDelayMinMs = 1000,
    this.randomDelayMaxMs = 4000,
    this.parDurationMs = 2000,
    this.parRepeatCount = 1,
    this.parIntervalMs = 5000,
    this.stageDurationMs = 60000,
    this.drillMode = DrillMode.standard,
    this.drillId,
    this.keepScreenAwake = true,
    this.visualFlash = true,
    this.hapticOnBeep = false,
    this.themeMode = AppThemeMode.system,
    this.historyCap = 500,
    this.localeCode,
    this.hudStyle = HudStyle.splits,
    this.hudCorner = HudCorner.topLeft,
    this.hudEndCard = true,
    this.hudClearOfButtons = false,
    this.exportWholeVideo = false,
  });

  /// 0–100 user-facing sensitivity. Higher = more sensitive.
  /// Threshold passed to the detector is `1 - sensitivityPercent / 100`.
  final int sensitivityPercent;
  final int echoFilterMs;

  /// Whether to band-pass the mic signal before peak detection. Rejects loud
  /// non-shot sounds that sit mostly outside the gunshot energy band.
  final bool bandFilterEnabled;

  /// Low-cut (high-pass) frequency in Hz. Anything below is attenuated.
  final int bandLowHz;

  /// High-cut (low-pass) frequency in Hz. Anything above is attenuated.
  final int bandHighHz;

  final double beepVolume;

  /// Extra latency (ms) to subtract from shot times on top of the acoustic
  /// auto-calibration — for output delay the mic can't measure itself, e.g. a
  /// Bluetooth speaker the phone mic doesn't pick up. 0 = rely purely on the
  /// measured beep onset. See issue #18.
  final int audioLatencyOffsetMs;

  /// Learned audio output latency (ms): how long after a beep is requested
  /// it becomes audible on this phone and output route. The flash and the
  /// haptic are delayed by this amount so all three signals land together.
  /// Refined from every acoustically measured beep onset; not user-facing.
  final int beepLatencyEstimateMs;

  final DelayMode delayMode;
  final int fixedDelayMs;
  final int randomDelayMinMs;
  final int randomDelayMaxMs;
  final int parDurationMs;

  /// Number of par beeps fired per string (only when [drillMode] is
  /// [DrillMode.par]). 1 = a single par beep, 2..N = beep at every multiple of
  /// [parDurationMs] up to N beeps.
  final int parRepeatCount;

  /// Rest delay inserted between consecutive par beeps. 0 = back-to-back
  /// (legacy behavior). With par=2s, repeat=4, interval=4s the beeps fire at
  /// 2s, 8s, 14s, 20s.
  final int parIntervalMs;

  /// Duration of a single Stage drill window. Stage = "long par" — one beep
  /// fires at this point. Slider goes in integer seconds.
  final int stageDurationMs;
  final DrillMode drillMode;

  /// The saved drill that was applied last (`CustomDrill.id`), by the user or
  /// by a playlist, or null for none. It tells apart drills that hold the
  /// same values (issue #112). It stays when one of the values above is
  /// changed by hand, so it does not say that they are still those of the
  /// drill: `activeDrillProvider` does.
  final int? drillId;
  final bool keepScreenAwake;
  final bool visualFlash;
  final bool hapticOnBeep;
  final AppThemeMode themeMode;
  final int historyCap;

  /// Two-letter language code (e.g. `en`, `de`). `null` follows the device.
  final String? localeCode;

  /// The video overlay's last choices in the export options.
  final HudStyle hudStyle;
  final HudCorner hudCorner;
  final bool hudEndCard;

  /// Whether the overlay on a tall video keeps clear of the buttons Reels,
  /// Shorts and TikTok draw over it.
  final bool hudClearOfButtons;

  /// The last length in the export options: the whole video, or the string
  /// with a few seconds around it.
  final bool exportWholeVideo;

  static const int historyCapMin = 50;
  static const int historyCapMax = 5000;
  static const int parRepeatMin = 1;
  static const int parRepeatMax = 20;
  static const int stageDurationMinMs = 1000;
  static const int stageDurationMaxMs = 200000;

  /// The longest start delay: the fixed one, and both ends of the random
  /// one. The shortest is none at all.
  static const int delayMaxMs = 10000;
  static const int parDurationMinMs = 100;
  static const int parDurationMaxMs = 30000;

  /// The longest rest between two par repetitions; the shortest is none.
  static const int parIntervalMaxMs = 30000;

  /// The delay, par and rest sliders move in tenths of a second, the stage
  /// slider in whole seconds. With the ranges above these say which drills
  /// the settings can make, and so which ones a shared drill code may hold
  /// (`DrillCode`, issue #92).
  static const int durationStepMs = 100;
  static const int stageDurationStepMs = 1000;
  static const int bandLowMinHz = 50;
  static const int bandLowMaxHz = 2000;
  static const int bandHighMinHz = 1000;
  static const int bandHighMaxHz = 12000;
  static const int audioLatencyOffsetMinMs = 0;
  static const int audioLatencyOffsetMaxMs = 500;

  /// Typical Android media-stream output latency before any measurement.
  static const int defaultBeepLatencyEstimateMs = 60;

  /// Amplitude threshold (0..1) derived from [sensitivityPercent].
  double get detectionThreshold =>
      ((100 - sensitivityPercent.clamp(0, 100)) / 100).clamp(0.0, 1.0);

  AppSettings copyWith({
    int? sensitivityPercent,
    int? echoFilterMs,
    bool? bandFilterEnabled,
    int? bandLowHz,
    int? bandHighHz,
    double? beepVolume,
    int? audioLatencyOffsetMs,
    int? beepLatencyEstimateMs,
    DelayMode? delayMode,
    int? fixedDelayMs,
    int? randomDelayMinMs,
    int? randomDelayMaxMs,
    int? parDurationMs,
    int? parRepeatCount,
    int? parIntervalMs,
    int? stageDurationMs,
    DrillMode? drillMode,
    int? drillId,
    bool clearDrillId = false,
    bool? keepScreenAwake,
    bool? visualFlash,
    bool? hapticOnBeep,
    AppThemeMode? themeMode,
    int? historyCap,
    String? localeCode,
    bool clearLocaleCode = false,
    HudStyle? hudStyle,
    HudCorner? hudCorner,
    bool? hudEndCard,
    bool? hudClearOfButtons,
    bool? exportWholeVideo,
  }) =>
      AppSettings(
        sensitivityPercent: sensitivityPercent ?? this.sensitivityPercent,
        echoFilterMs: echoFilterMs ?? this.echoFilterMs,
        bandFilterEnabled: bandFilterEnabled ?? this.bandFilterEnabled,
        bandLowHz: bandLowHz ?? this.bandLowHz,
        bandHighHz: bandHighHz ?? this.bandHighHz,
        beepVolume: beepVolume ?? this.beepVolume,
        audioLatencyOffsetMs:
            audioLatencyOffsetMs ?? this.audioLatencyOffsetMs,
        beepLatencyEstimateMs:
            beepLatencyEstimateMs ?? this.beepLatencyEstimateMs,
        delayMode: delayMode ?? this.delayMode,
        fixedDelayMs: fixedDelayMs ?? this.fixedDelayMs,
        randomDelayMinMs: randomDelayMinMs ?? this.randomDelayMinMs,
        randomDelayMaxMs: randomDelayMaxMs ?? this.randomDelayMaxMs,
        parDurationMs: parDurationMs ?? this.parDurationMs,
        parRepeatCount: parRepeatCount ?? this.parRepeatCount,
        parIntervalMs: parIntervalMs ?? this.parIntervalMs,
        stageDurationMs: stageDurationMs ?? this.stageDurationMs,
        drillMode: drillMode ?? this.drillMode,
        drillId: clearDrillId ? null : (drillId ?? this.drillId),
        keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
        visualFlash: visualFlash ?? this.visualFlash,
        hapticOnBeep: hapticOnBeep ?? this.hapticOnBeep,
        themeMode: themeMode ?? this.themeMode,
        historyCap: historyCap ?? this.historyCap,
        localeCode:
            clearLocaleCode ? null : (localeCode ?? this.localeCode),
        hudStyle: hudStyle ?? this.hudStyle,
        hudCorner: hudCorner ?? this.hudCorner,
        hudEndCard: hudEndCard ?? this.hudEndCard,
        hudClearOfButtons: hudClearOfButtons ?? this.hudClearOfButtons,
        exportWholeVideo: exportWholeVideo ?? this.exportWholeVideo,
      );
}
