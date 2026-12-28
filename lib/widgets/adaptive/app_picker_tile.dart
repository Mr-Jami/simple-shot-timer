// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../../theme/apple_look.dart';
import 'apple_action_sheet.dart';

/// A row that picks one of [options], each a value and its name: with a
/// dropdown on Android, with an action sheet on iPhone. For few choices that
/// can all be seen at once, `EnumChoice` is the control.
class AppPickerTile<T> extends StatelessWidget {
  const AppPickerTile({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (!context.appleLook) {
      return ListTile(
        title: Text(title),
        trailing: DropdownButton<T>(
          value: value,
          onChanged: (v) => onChanged(v as T),
          items: [
            for (final (option, name) in options)
              DropdownMenuItem(value: option, child: Text(name)),
          ],
        ),
      );
    }
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final current = options.where((o) => o.$1 == value).firstOrNull;
    return ListTile(
      title: Text(title),
      trailing: ConstrainedBox(
        // The row's name keeps its half, however large the text is.
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width / 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                current?.$2 ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(color: color),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.unfold_more, size: 18, color: color),
          ],
        ),
      ),
      onTap: () => _openSheet(context),
    );
  }

  Future<void> _openSheet(BuildContext context) async {
    final picked = await showAppleActionSheet<T>(
      context,
      title: title,
      actions: [
        for (final (option, name) in options)
          AppleSheetAction(
            value: option,
            label: name,
            selected: option == value,
          ),
      ],
    );
    if (picked != null && context.mounted) onChanged(picked.value);
  }
}
