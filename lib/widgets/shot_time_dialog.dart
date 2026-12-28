// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../i18n/units.dart';
import '../utils/shot_time.dart';
import 'adaptive/app_dialog.dart';
import 'adaptive/app_text_field.dart';

/// Asks for the time of a shot in seconds, prefilled with [initialMs].
/// Resolves to the time in ms, or to null when cancelled.
///
/// Only a time that [parseShotTimeMs] reads can be confirmed. The allowed
/// range stands under the field, in the words of the sliders' dialogs, and
/// becomes the field's error while the text is anything else.
Future<int?> showShotTimeDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required int initialMs,
}) =>
    showAppDialog<int>(
      context: context,
      builder: (_) => _ShotTimeDialog(
        title: title,
        confirmLabel: confirmLabel,
        initialMs: initialMs,
      ),
    );

/// Stateful so the confirm button can follow the text, and so the
/// controller goes with the dialog, after its closing animation.
class _ShotTimeDialog extends StatefulWidget {
  const _ShotTimeDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialMs,
  });

  final String title;
  final String confirmLabel;
  final int initialMs;

  @override
  State<_ShotTimeDialog> createState() => _ShotTimeDialogState();
}

class _ShotTimeDialogState extends State<_ShotTimeDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final text = shotTimeUnit.editText(
      widget.initialMs.clamp(0, maxShotTimeMs),
    );
    _controller = TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        // The caret at the end, set here. Left to the field, the caret gets
        // a drag handle on Android, and the handle covers the range line.
        selection: TextSelection.collapsed(offset: text.length),
      ),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text.trim();
    // The unit of the sliders, so that the range reads as theirs does.
    final unit = context.secondsUnit(decimals: shotTimeUnit.decimals);
    final ms = parseShotTimeMs(text, unit: unit);
    final range = context.tr(
      'settings.editRange',
      args: {'range': unit.rangeHint(0, maxShotTimeMs)},
    );
    void confirm() {
      if (ms != null) Navigator.pop(context, ms);
    }

    return AppDialog(
      title: widget.title,
      content: AppTextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        label: context.tr('review.timeSecondsLabel'),
        helper: range,
        // An empty field is not wrong yet: the time is still to come.
        error: text.isEmpty || ms != null ? null : range,
        onSubmitted: (_) => confirm(),
      ),
      actions: [
        AppDialogAction(
          label: context.tr('common.cancel'),
          role: AppDialogRole.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppDialogAction(
          label: widget.confirmLabel,
          role: AppDialogRole.confirm,
          onPressed: ms == null ? null : confirm,
        ),
      ],
    );
  }
}
