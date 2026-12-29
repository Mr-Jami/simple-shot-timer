// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../utils/slider_math.dart';
import '../utils/slider_units.dart';
import 'adaptive/app_dialog.dart';
import 'adaptive/app_slider.dart';
import 'adaptive/app_text_field.dart';

/// Settings row with a labeled slider and a tap-to-type value readout.
/// Tapping the value opens a numeric edit dialog; typed values are parsed by
/// [unit], snapped to [step] and clamped to the range before [onChanged].
class SettingsIntSlider extends StatelessWidget {
  const SettingsIntSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.unit,
    this.display,
    this.magnet,
    this.contentPadding,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final SliderUnit<int> unit;

  /// Optional row readout override (e.g. pluralized counts); dialog input
  /// still goes through [unit].
  final String Function(int)? display;

  /// Drags magnetically settle on multiples of this value; null disables.
  final int? magnet;
  final EdgeInsetsGeometry? contentPadding;
  final ValueChanged<int> onChanged;

  /// Called with the value a change has ended on: when the slider is let
  /// go after a drag, a tap or a screen reader's step, and when a typed
  /// value is confirmed. [onChanged] comes first, for every value on the
  /// way; a change that ends where it began is told here only.
  final ValueChanged<int>? onChangeEnd;

  int _snap(double v) {
    final m = magnet;
    return m == null
        ? clampToStep(v, min: min, max: max, step: step)
        : softSnap(v, min: min, max: max, step: step, magnet: m);
  }

  @override
  Widget build(BuildContext context) {
    final divisions = ((max - min) / step).round();
    final onChangeEnd = this.onChangeEnd;
    return _SliderRow(
      label: label,
      valueText: (display ?? unit.format)(value),
      onEditTap: () => _edit(context),
      contentPadding: contentPadding,
      slider: AppSlider(
        value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
        min: min.toDouble(),
        max: max.toDouble(),
        divisions: divisions <= 0 ? null : divisions,
        onChanged: (v) => onChanged(_snap(v)),
        onChangeEnd:
            onChangeEnd == null ? null : (v) => onChangeEnd(_snap(v)),
      ),
    );
  }

  Future<void> _edit(BuildContext context) => _showSliderEditDialog<int>(
        context: context,
        label: label,
        value: value,
        min: min,
        max: max,
        unit: unit,
        clampAndSnap: (raw) =>
            clampToStep(raw, min: min, max: max, step: step),
        onChanged: (v) {
          onChanged(v);
          onChangeEnd?.call(v);
        },
      );
}

/// Double-valued sibling of [SettingsIntSlider] (e.g. beep volume 0..1).
class SettingsDoubleSlider extends StatelessWidget {
  const SettingsDoubleSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.unit,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double step;
  final SliderUnit<double> unit;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SliderRow(
      label: label,
      valueText: unit.format(value),
      onEditTap: () => _edit(context),
      slider: AppSlider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: ((max - min) / step).round(),
        onChanged: onChanged,
      ),
    );
  }

  Future<void> _edit(BuildContext context) => _showSliderEditDialog<double>(
        context: context,
        label: label,
        value: value,
        min: min,
        max: max,
        unit: unit,
        clampAndSnap: (raw) =>
            clampToStepDouble(raw, min: min, max: max, step: step),
        onChanged: onChanged,
      );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.onEditTap,
    required this.slider,
    this.contentPadding,
  });

  final String label;
  final String valueText;
  final VoidCallback onEditTap;
  final Widget slider;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: contentPadding,
      title: Row(
        children: [
          Expanded(child: Text(label)),
          InkWell(
            onTap: onEditTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                valueText,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      subtitle: slider,
    );
  }
}

/// Prefilled numeric entry dialog. Commits via [onChanged] only when the
/// input parses and differs from [value]; cancel or unparsable input is a
/// no-op.
Future<void> _showSliderEditDialog<T extends num>({
  required BuildContext context,
  required String label,
  required T value,
  required T min,
  required T max,
  required SliderUnit<T> unit,
  required T Function(T raw) clampAndSnap,
  required ValueChanged<T> onChanged,
}) async {
  final initial = unit.editText(value);
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  T? submit(String text) {
    final parsed = unit.parse(text);
    return parsed == null ? null : clampAndSnap(parsed);
  }

  final result = await showAppDialog<T>(
    context: context,
    builder: (ctx) => AppDialog(
      title: label,
      content: AppTextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: unit.isDecimal),
        suffix: unit.suffix.trim(),
        helper: ctx.tr(
          'settings.editRange',
          args: {'range': unit.rangeHint(min, max)},
        ),
        onSubmitted: (text) => Navigator.pop(ctx, submit(text)),
      ),
      actions: [
        AppDialogAction(
          label: ctx.tr('common.cancel'),
          role: AppDialogRole.cancel,
          onPressed: () => Navigator.pop(ctx),
        ),
        AppDialogAction(
          label: ctx.tr('common.ok'),
          role: AppDialogRole.confirm,
          onPressed: () => Navigator.pop(ctx, submit(controller.text)),
        ),
      ],
    ),
  );
  if (result != null && result != value) {
    onChanged(result);
  }
}
