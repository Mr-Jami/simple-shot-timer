// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import 'empty_state.dart';

/// Stands in place of saved strings that could not be read: [message] says
/// so, and "Try again" reads them once more.
class LoadFailed extends StatefulWidget {
  const LoadFailed({super.key, required this.message, required this.onRetry});

  final String message;

  /// Reads them again. The future fails when that fails too.
  final Future<void> Function() onRetry;

  @override
  State<LoadFailed> createState() => _LoadFailedState();
}

class _LoadFailedState extends State<LoadFailed> {
  var _tries = 0;

  Future<void> _retry() async {
    try {
      await widget.onRetry();
    } catch (_) {
      // Logged where every failed read is (LogProviderFailures). The
      // message stays, and says so once more.
      if (mounted) setState(() => _tries++);
    }
  }

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.error_outline,
        message: widget.message,
        spokenRound: _tries,
        actionIcon: Icons.refresh,
        actionLabel: context.tr('common.tryAgain'),
        onAction: _retry,
      );
}
