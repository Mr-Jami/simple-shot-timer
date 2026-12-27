// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';

/// Asks [title], with [body] under it where the question needs more words;
/// true only when the user picks [confirmLabel]. The other button says
/// [cancelLabel], or Cancel. Unless [dismissible], a tap outside or Back
/// does nothing: the user has to pick a button. With [destructive] the
/// confirming button is red: for a delete that nothing brings back.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? body,
  required String confirmLabel,
  String? cancelLabel,
  bool dismissible = true,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) => PopScope(
      canPop: dismissible,
      child: AlertDialog(
        // Large text can need more room than the screen has. Without this
        // the end of [body] is cut off, with nothing to show for it.
        scrollable: true,
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(cancelLabel ?? ctx.tr('common.cancel')),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
  return result ?? false;
}
