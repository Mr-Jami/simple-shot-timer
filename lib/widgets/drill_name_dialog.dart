// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import 'adaptive/app_dialog.dart';
import 'adaptive/app_text_field.dart';

/// Prompts for a name that follows the rules of a drill's name
/// ([CustomDrill.normalizeName], [CustomDrill.maxNameLength]): the name of a
/// playlist of drills. A drill itself is named in the drill editor (issue
/// #107). Resolves to the normalized name, or null when cancelled.
/// [fieldLabel] names the text field. [validate] receives the normalized
/// candidate and returns an error to show inline (which also disables
/// confirm), or null if it's fine.
Future<String?> showDrillNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String fieldLabel,
  String initial = '',
  String? Function(String normalized)? validate,
}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _DrillNameDialog(
        title: title,
        confirmLabel: confirmLabel,
        fieldLabel: fieldLabel,
        initial: initial,
        validate: validate,
      ),
    );

/// Stateful so the confirm button can follow the text live, and so the
/// controller is disposed with the dialog's own lifecycle (after the close
/// animation) rather than by the caller.
class _DrillNameDialog extends StatefulWidget {
  const _DrillNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.fieldLabel,
    required this.initial,
    required this.validate,
  });

  final String title;
  final String confirmLabel;
  final String fieldLabel;
  final String initial;
  final String? Function(String normalized)? validate;

  @override
  State<_DrillNameDialog> createState() => _DrillNameDialogState();
}

class _DrillNameDialogState extends State<_DrillNameDialog> {
  late final TextEditingController _controller;

  /// The name was accepted, and the dialog is closing. It is not checked
  /// again: by now it is in the list it is checked against (issue #160).
  var _confirmed = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initial.length,
      )
      ..addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  String get _normalized => CustomDrill.normalizeName(_controller.text);

  String? get _error => _confirmed || _normalized.isEmpty
      ? null
      : widget.validate?.call(_normalized);

  bool get _canConfirm => _normalized.isNotEmpty && _error == null;

  void _confirm() {
    if (_confirmed || !_canConfirm) return;
    _confirmed = true;
    Navigator.pop(context, _normalized);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: widget.title,
      content: AppTextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        inputFormatters: [
          LengthLimitingTextInputFormatter(CustomDrill.maxNameLength),
        ],
        label: widget.fieldLabel,
        error: _error,
        onSubmitted: (_) => _confirm(),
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
          onPressed: _canConfirm ? _confirm : null,
        ),
      ],
    );
  }
}
