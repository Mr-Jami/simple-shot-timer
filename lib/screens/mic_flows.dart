// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/providers.dart';
import '../widgets/adaptive/app_dialog.dart';

/// Runs [start], which needs the microphone. Before Android asks for it for
/// the first time, the app says why (issue #119): Android's own dialog gives
/// no reason. Left with Back, nothing is started, and the next tap on START
/// says it again.
///
/// Not on iOS: the dialog there carries the same words
/// (NSMicrophoneUsageDescription).
Future<void> startWithMicReason(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() start,
) async {
  if (defaultTargetPlatform == TargetPlatform.android &&
      !ref.read(settingsServiceProvider).micAsked) {
    // Allowed already on a phone that had the app before it kept track.
    final allowed = await ref.read(micAccessServiceProvider).isAllowed();
    if (!context.mounted) return;
    // A tap in the meantime has opened something: this dialog, on a second
    // START, or another one, which the run must not go on under. Or it has
    // led to another tab, and STOP would be out of reach there.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (!Visibility.of(context)) return;
    if (allowed == false && !await _showMicReason(context)) return;
  }
  await start();
}

/// One button only, and it leads on to the system's dialog: the choice is
/// made there.
Future<bool> _showMicReason(BuildContext context) async {
  final go = await showAppDialog<bool>(
    context: context,
    // The second half of a double tap on START must not close it.
    dismissible: false,
    builder: (ctx) => AppDialog(
      icon: Icons.mic,
      content: Text(ctx.tr('mic.reason')),
      actions: [
        AppDialogAction(
          label: ctx.tr('mic.continue'),
          role: AppDialogRole.confirm,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return go ?? false;
}
