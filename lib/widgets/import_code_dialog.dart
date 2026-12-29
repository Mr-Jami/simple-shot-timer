// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_link.dart';
import 'adaptive/app_dialog.dart';
import 'adaptive/app_text_field.dart';

/// Asks for a shared drill's link or code, typed or pasted (issue #92): the
/// way in that needs no link to be opened, and so works everywhere.
/// Resolves to the text once [check] has nothing against it, or null when
/// cancelled.
///
/// [check] gets what is in the field and returns an error to show under it,
/// or null if it is fine.
///
/// The clipboard is read when the user taps Paste and at no other time: an
/// app that looks into it unasked gets the system's "pasted from" notice
/// and looks like it is snooping.
Future<String?> showImportCodeDialog(
  BuildContext context, {
  required String? Function(String text) check,
}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _ImportCodeDialog(check: check),
    );

class _ImportCodeDialog extends StatefulWidget {
  const _ImportCodeDialog({required this.check});

  final String? Function(String text) check;

  @override
  State<_ImportCodeDialog> createState() => _ImportCodeDialogState();
}

class _ImportCodeDialogState extends State<_ImportCodeDialog> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    _controller.text = text.length > DrillLink.maxTextLength
        ? text.substring(0, DrillLink.maxTextLength)
        : text;
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text.trim();
    // Read once for each change of the text.
    final error = text.isEmpty ? null : widget.check(text);
    final canConfirm = text.isNotEmpty && error == null;
    void confirm() {
      if (canConfirm) Navigator.pop(context, text);
    }

    return AppDialog(
      title: context.tr('import.action'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('import.pasteHint')),
          const SizedBox(height: 12),
          AppTextField(
            controller: _controller,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            minLines: 1,
            maxLines: 3,
            inputFormatters: [
              LengthLimitingTextInputFormatter(DrillLink.maxTextLength),
            ],
            label: context.tr('import.fieldLabel'),
            error: error,
            onSubmitted: (_) => confirm(),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            icon: const Icon(Icons.content_paste),
            label: Text(context.tr('import.paste')),
            onPressed: _paste,
          ),
        ],
      ),
      actions: [
        AppDialogAction(
          label: context.tr('common.cancel'),
          role: AppDialogRole.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppDialogAction(
          label: context.tr('import.continue'),
          role: AppDialogRole.confirm,
          onPressed: canConfirm ? confirm : null,
        ),
      ],
    );
  }
}
