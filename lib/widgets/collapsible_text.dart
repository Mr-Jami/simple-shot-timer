// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';

/// A text that shows its first lines and opens the rest in place (issue
/// #108): a playlist's notes, which at their longest would push what comes
/// after them off the screen.
///
/// A text of up to [maxLines] lines is shown whole, with no button. A
/// longer one ends in "Show more", which turns into "Show less". It starts
/// closed every time it is built anew.
class CollapsibleText extends StatefulWidget {
  const CollapsibleText({
    super.key,
    required this.text,
    this.style,
    this.maxLines = 6,
  });

  final String text;

  /// How [text] is written; the surrounding text style if null.
  final TextStyle? style;

  /// The lines a closed text shows.
  final int maxLines;

  @override
  State<CollapsibleText> createState() => _CollapsibleTextState();
}

class _CollapsibleTextState extends State<CollapsibleText> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Measured the way the text below is laid out, to know whether
        // there is more of it than the closed text shows.
        final measure = TextPainter(
          text: TextSpan(
            text: widget.text,
            style: DefaultTextStyle.of(context).style.merge(widget.style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: widget.maxLines,
        )..layout(maxWidth: constraints.maxWidth);
        final long = measure.didExceedMaxLines;
        measure.dispose();
        final closed = long && !_open;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.text,
              style: widget.style,
              maxLines: closed ? widget.maxLines : null,
              overflow: closed ? TextOverflow.ellipsis : null,
            ),
            if (long)
              TextButton(
                // Its word starts where the text starts.
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() => _open = !_open),
                child: Text(
                  context.tr(_open ? 'common.showLess' : 'common.showMore'),
                ),
              ),
          ],
        );
      },
    );
  }
}
