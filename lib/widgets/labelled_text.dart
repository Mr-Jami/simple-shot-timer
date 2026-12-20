// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import 'collapsible_text.dart';

/// A text set apart as what it is: a box with its label (issues #92 and
/// #108). For words that are not the app's own, the name and the notes of
/// something shared: plain text that cannot be tapped, never a heading and
/// never on a button, so it cannot pose as something the app says.
class LabelledText extends StatelessWidget {
  const LabelledText({
    super.key,
    required this.label,
    required this.text,
    this.style,
    this.maxLines,
    this.opens = false,
    this.detail,
  });

  /// What the text is, in the app's words.
  final String label;

  final String text;

  /// How [text] is written; the body style if null.
  final TextStyle? style;

  /// Most lines of [text] that are shown; all of it if null.
  final int? maxLines;

  /// Whether a text of more than [maxLines] lines opens in place
  /// ([CollapsibleText]). If not, it is cut there for good.
  final bool opens;

  /// A line of the app's own under the text.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = this.detail;
    final maxLines = this.maxLines;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 2),
            if (opens && maxLines != null)
              CollapsibleText(
                text: text,
                maxLines: maxLines,
                style: style ?? theme.textTheme.bodyMedium,
              )
            else
              Text(
                text,
                maxLines: maxLines,
                overflow: maxLines == null ? null : TextOverflow.ellipsis,
                style: style ?? theme.textTheme.bodyMedium,
              ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(detail, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}
