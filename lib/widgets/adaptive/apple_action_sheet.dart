// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../i18n/app_localizations.dart';

/// One line of an [showAppleActionSheet].
class AppleSheetAction<T> {
  const AppleSheetAction({
    required this.value,
    required this.label,
    this.destructive = false,
    this.selected,
  });

  final T value;
  final String label;

  /// Red: it deletes something.
  final bool destructive;

  /// Whether this is the current choice, which has a check mark. Null in a
  /// list of things to do.
  final bool? selected;
}

/// Slides an iPhone action sheet up, with Cancel under it. Answers with the
/// line that was tapped, or with null when the sheet was closed. The line
/// itself, not its value: a value may be null too.
///
/// For the controls in this folder. Pages use `AppMenuButton` and
/// `AppPickerTile`, which show this on iPhone only.
Future<AppleSheetAction<T>?> showAppleActionSheet<T>(
  BuildContext context, {
  String? title,
  required List<AppleSheetAction<T>> actions,
}) =>
    showCupertinoModalPopup<AppleSheetAction<T>>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: title == null ? null : Text(title),
        actions: [
          for (final action in actions)
            Semantics(
              selected: action.selected,
              child: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(ctx, action),
                child: _Label(action),
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('common.cancel')),
        ),
      ),
    );

class _Label extends StatelessWidget {
  const _Label(this.action);

  final AppleSheetAction<Object?> action;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      action.label,
      textAlign: TextAlign.center,
      // The app's red, not the one of iOS.
      style: action.destructive
          ? TextStyle(color: Theme.of(context).colorScheme.error)
          : null,
    );
    if (action.selected != true) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: text),
        const SizedBox(width: 8),
        Icon(Icons.check, color: DefaultTextStyle.of(context).style.color),
      ],
    );
  }
}
