// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../i18n/units.dart';
import '../models/app_settings.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';
import '../utils/slider_units.dart';
import 'settings_slider.dart';
import 'settings_widgets.dart';

/// Duration sliders magnetically settle on half-second multiples (issue #14).
const _kDurationMagnetMs = 500;

/// The controls that set up a drill: its mode, its start delay and the par
/// or stage time its mode needs. Only what the chosen mode and delay use is
/// shown; the values of the others are kept for their return.
///
/// The one set of them in the app. Timer setup shows them over the settings
/// (issue #115) and the drill editor over its draft (issue #107), so the
/// ranges, the steps and the rules are the same wherever a drill is made.
/// The sensitivity, the one drill value with a page of its own in Settings,
/// is [SensitivitySlider].
///
/// Each control reports what it changes through [onChange], as a
/// [DrillConfigChange] for whoever holds the drill to apply.
class DrillControls extends StatelessWidget {
  const DrillControls({
    super.key,
    required this.config,
    required this.onChange,
    this.standardAllowed = true,
  });

  /// The drill as the controls show it.
  final DrillConfig config;
  final ValueChanged<DrillConfigChange> onChange;

  /// False where the drill is made for a playlist, which only takes a drill
  /// that has a last beep (issue #89): Standard is greyed out then, with the
  /// reason under the modes.
  final bool standardAllowed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSection(context.tr('settings.section.drillMode')),
        EnumChoice<DrillMode>(
          values: DrillMode.values,
          current: config.drillMode,
          labelOf: (m) => m.labelFor(context),
          isEnabled: (m) => standardAllowed || m != DrillMode.standard,
          onChanged: (m) => onChange((c) => c.copyWith(drillMode: m)),
        ),
        if (!standardAllowed)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              context.tr('playlists.standardExcluded'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        SettingsSection(context.tr('settings.section.startDelay')),
        EnumChoice<DelayMode>(
          values: DelayMode.values,
          current: config.delayMode,
          labelOf: (m) => m.labelFor(context),
          onChanged: (m) => onChange((c) => c.copyWith(delayMode: m)),
        ),
        if (config.delayMode == DelayMode.fixed)
          SettingsIntSlider(
            label: context.tr('settings.fixedDelay'),
            value: config.fixedDelayMs,
            min: 0,
            max: AppSettings.delayMaxMs,
            step: AppSettings.durationStepMs,
            unit: context.secondsUnit(),
            magnet: _kDurationMagnetMs,
            onChanged: (v) => onChange((c) => c.copyWith(fixedDelayMs: v)),
          ),
        if (config.delayMode == DelayMode.random) ...[
          SettingsIntSlider(
            label: context.tr('settings.randomMin'),
            value: config.randomDelayMinMs,
            min: 0,
            max: AppSettings.delayMaxMs,
            step: AppSettings.durationStepMs,
            unit: context.secondsUnit(),
            magnet: _kDurationMagnetMs,
            onChanged: (v) => onChange((c) => c.withRandomDelayMin(v)),
          ),
          SettingsIntSlider(
            label: context.tr('settings.randomMax'),
            value: config.randomDelayMaxMs,
            min: 0,
            max: AppSettings.delayMaxMs,
            step: AppSettings.durationStepMs,
            unit: context.secondsUnit(),
            magnet: _kDurationMagnetMs,
            onChanged: (v) => onChange((c) => c.withRandomDelayMax(v)),
          ),
        ],
        if (config.drillMode == DrillMode.par) ...[
          SettingsSection(context.tr('settings.section.parTime')),
          SettingsIntSlider(
            label: context.tr('settings.parDuration'),
            value: config.parDurationMs,
            min: AppSettings.parDurationMinMs,
            max: AppSettings.parDurationMaxMs,
            step: AppSettings.durationStepMs,
            unit: context.secondsUnit(),
            magnet: _kDurationMagnetMs,
            onChanged: (v) => onChange((c) => c.copyWith(parDurationMs: v)),
          ),
          SettingsIntSlider(
            label: context.tr('settings.parRepeatCount'),
            value: config.parRepeatCount,
            min: AppSettings.parRepeatMin,
            max: AppSettings.parRepeatMax,
            step: 1,
            unit: countUnit,
            display: (v) => v == 1
                ? context.tr('settings.parBeepSingle')
                : context.tr('settings.parBeepMany', args: {'count': v}),
            onChanged: (v) => onChange((c) => c.copyWith(parRepeatCount: v)),
          ),
          if (config.parRepeatCount > 1)
            SettingsIntSlider(
              label: context.tr('settings.parInterval'),
              value: config.parIntervalMs,
              min: 0,
              max: AppSettings.parIntervalMaxMs,
              step: AppSettings.durationStepMs,
              unit: context.secondsUnit(),
              magnet: _kDurationMagnetMs,
              onChanged: (v) => onChange((c) => c.copyWith(parIntervalMs: v)),
            ),
        ],
        if (config.drillMode == DrillMode.stage) ...[
          SettingsSection(context.tr('settings.section.stage')),
          SettingsIntSlider(
            label: context.tr('settings.stageDuration'),
            value: config.stageDurationMs,
            min: AppSettings.stageDurationMinMs,
            max: AppSettings.stageDurationMaxMs,
            step: AppSettings.stageDurationStepMs,
            unit: context.secondsUnit(decimals: 0),
            onChanged: (v) => onChange((c) => c.copyWith(stageDurationMs: v)),
          ),
        ],
      ],
    );
  }
}

/// How loud a sound has to be to count as a shot, in percent: the drill
/// value that [DrillControls] leaves out. In Settings it is on the Shot
/// detection page, with the rest of what tunes detection; the drill editor
/// shows it under the drill's times.
class SensitivitySlider extends StatelessWidget {
  const SensitivitySlider({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SettingsIntSlider(
      label: context.tr('settings.sensitivity'),
      value: value,
      min: 0,
      max: 100,
      step: 1,
      unit: percentUnit,
      onChanged: onChanged,
    );
  }
}
