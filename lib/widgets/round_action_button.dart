// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import 'pill_button.dart';

/// The second, quieter action next to the [PillButton]: a circle of the
/// same height. Grey where the pill is ink, so the pill stays the one that
/// says what comes next.
///
/// It shows its icon over a short label (STOP during the break of a
/// playlist) or, with [showLabel] off, the icon alone (repeat after a drill
/// of a playlist). The label is then the tooltip and what a screen reader
/// says.
class RoundActionButton extends StatelessWidget {
  const RoundActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.showLabel = true,
  });

  static const double size = PillButton.height;

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = Semantics(
      button: true,
      child: SizedBox.square(
        dimension: size,
        child: Material(
          color: scheme.surfaceContainerHighest,
          shape: CircleBorder(side: BorderSide(color: scheme.outline)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: showLabel
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 32, color: scheme.onSurface),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Icon(icon, size: 40, color: scheme.onSurface),
          ),
        ),
      ),
    );
    return showLabel ? button : Tooltip(message: label, child: button);
  }
}
