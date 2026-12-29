// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../../theme/apple_look.dart';
import 'apple_action_sheet.dart';

/// One entry of an [AppMenuButton].
class AppMenuItem<T> {
  const AppMenuItem({
    required this.value,
    required this.label,
    this.enabled = true,
    this.destructive = false,
  });

  final T value;
  final String label;
  final bool enabled;

  /// Red: it deletes something.
  final bool destructive;
}

/// The button with the three dots: a menu beside it on Android, an action
/// sheet on iPhone. An entry that is not [AppMenuItem.enabled] is greyed out
/// in the menu and left out of the sheet, which has no greyed-out lines.
class AppMenuButton<T extends Object> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.items,
    required this.onSelected,
    this.sheetTitle,
    this.iconColor,
  });

  final List<AppMenuItem<T>> items;
  final ValueChanged<T> onSelected;

  /// What the entries are about, for the sheet: it comes up at the bottom of
  /// the screen, away from the row it belongs to. Not needed where the page
  /// itself is what the menu is about.
  final String? sheetTitle;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    if (context.appleLook) {
      return IconButton(
        tooltip: MaterialLocalizations.of(context).showMenuTooltip,
        color: iconColor,
        icon: Icon(Icons.adaptive.more),
        onPressed: () => _openSheet(context),
      );
    }
    return PopupMenuButton<T>(
      iconColor: iconColor,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final item in items)
          PopupMenuItem(
            value: item.value,
            enabled: item.enabled,
            child: Text(
              item.label,
              style: item.destructive
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
          ),
      ],
    );
  }

  Future<void> _openSheet(BuildContext context) async {
    final picked = await showAppleActionSheet<T>(
      context,
      title: sheetTitle,
      actions: [
        for (final item in items)
          if (item.enabled)
            AppleSheetAction(
              value: item.value,
              label: item.label,
              destructive: item.destructive,
            ),
      ],
    );
    // As with the menu: nothing happens once the button is gone.
    if (picked != null && context.mounted) onSelected(picked.value);
  }
}
