// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/motion.dart';
import 'spoken_text.dart';

/// Says what is wrong for as long as it is so, with a button for what to do
/// about it where the page has none of its own. Takes no room, the gap below
/// it included, while [text] is null.
class NoticePanel extends StatefulWidget {
  const NoticePanel({
    super.key,
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final IconData icon;

  /// What is wrong, or null while nothing is.
  final String? text;

  final String? actionLabel;

  /// Returns a future when it tries to put things right, done once the try
  /// is over. If the panel is still there then, it says its text again.
  final FutureOr<void> Function()? onAction;

  @override
  State<NoticePanel> createState() => _NoticePanelState();
}

class _NoticePanelState extends State<NoticePanel> {
  var _tries = 0;

  Future<void> _act() async {
    final tried = widget.onAction!();
    if (tried is! Future<void>) return;
    await tried;
    if (mounted) setState(() => _tries++);
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    return AnimatedSize(
      duration: motion(context, kMotionMedium),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _panel(Theme.of(context).colorScheme, text),
            ),
    );
  }

  Widget _panel(ColorScheme scheme, String text) {
    final actionLabel = widget.actionLabel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, actionLabel == null ? 12 : 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(widget.icon, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(child: SpokenText(text, round: _tries)),
              ],
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton(
                  onPressed: _act,
                  child: Text(actionLabel),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
