// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme/apple_look.dart';

/// Shows [builder]'s [AppDialog]. A tap outside closes it on Android, unless
/// [dismissible] is off; an iPhone alert always waits for one of its buttons.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dismissible = true,
}) =>
    context.appleLook
        ? showCupertinoDialog<T>(context: context, builder: builder)
        : showDialog<T>(
            context: context,
            barrierDismissible: dismissible,
            builder: builder,
          );

/// What a button of an [AppDialog] is for, which decides how it looks.
enum AppDialogRole {
  /// Closes the dialog and changes nothing. On Android it looks like
  /// [plain]; on iPhone it has a place of its own.
  cancel,

  /// One more way on, beside the one that stands out.
  plain,

  /// The way on: filled on Android, bold on iPhone.
  confirm,

  /// The way on, in red: it deletes something for good.
  destructive,
}

/// A button of an [AppDialog].
class AppDialogAction {
  const AppDialogAction({
    required this.label,
    required this.onPressed,
    this.role = AppDialogRole.plain,
    this.icon,
    this.done = false,
  }) : onPressedAt = null;

  /// For a button that has to say where it is, as the share sheet asks for.
  const AppDialogAction.at({
    required this.label,
    required ValueChanged<Rect> this.onPressedAt,
    this.role = AppDialogRole.plain,
    this.icon,
  })  : onPressed = null,
        done = false;

  final String label;

  /// Null greys the button out.
  final VoidCallback? onPressed;

  /// Gets the place of the button on the screen.
  final ValueChanged<Rect>? onPressedAt;
  final AppDialogRole role;

  /// On Android only: the buttons of an iPhone alert have none.
  final IconData? icon;

  /// Shows a check mark, on both: the tap has done its work, and the dialog
  /// stays open.
  final bool done;

  /// What a tap does, for the button built with [button].
  VoidCallback? _tap(BuildContext button) {
    final at = onPressedAt;
    if (at == null) return onPressed;
    return () {
      final box = button.findRenderObject()! as RenderBox;
      at(box.localToGlobal(Offset.zero) & box.size);
    };
  }
}

/// A dialog in the look of the platform: Material on Android, an iPhone
/// alert on iOS. Every dialog of the app is one, shown with [showAppDialog].
/// A question with two answers is `confirmDialog`; a text field in here is an
/// `AppTextField`.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    required this.actions,
    this.scrollable = false,
    this.actionsAlignment,
  });

  final IconData? icon;
  final String? title;
  final Widget? content;

  /// Cancel first, the way on last.
  final List<AppDialogAction> actions;

  /// On Android: whether title and content scroll when they are higher than
  /// the screen. An iPhone alert always does that.
  final bool scrollable;

  /// Where the buttons stand on Android.
  final MainAxisAlignment? actionsAlignment;

  @override
  Widget build(BuildContext context) =>
      context.appleLook ? _apple(context) : _material(context);

  Widget _material(BuildContext context) {
    final icon = this.icon;
    final title = this.title;
    return AlertDialog(
      icon: icon == null ? null : Icon(icon),
      title: title == null ? null : Text(title),
      content: content,
      scrollable: scrollable,
      actionsAlignment: actionsAlignment,
      actions: [
        for (final action in actions)
          Builder(builder: (button) => _materialButton(button, action)),
      ],
    );
  }

  Widget _materialButton(BuildContext context, AppDialogAction action) {
    final icon = action.done ? Icons.check : action.icon;
    final label = Text(action.label);
    final onPressed = action._tap(context);
    switch (action.role) {
      case AppDialogRole.cancel:
      case AppDialogRole.plain:
        return icon == null
            ? TextButton(onPressed: onPressed, child: label)
            : TextButton.icon(
                onPressed: onPressed,
                icon: Icon(icon),
                label: label,
              );
      case AppDialogRole.confirm:
        return FilledButton(onPressed: onPressed, child: label);
      case AppDialogRole.destructive:
        final scheme = Theme.of(context).colorScheme;
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: onPressed,
          child: label,
        );
    }
  }

  Widget _apple(BuildContext context) {
    final icon = this.icon;
    final title = this.title;
    final content = this.content;
    return CupertinoAlertDialog(
      title: title != null
          ? Text(title)
          : icon != null
              ? Icon(icon)
              : null,
      // An alert puts its text right under the title. A field needs more room.
      content: title == null || content == null || content is Text
          ? content
          : Padding(padding: const EdgeInsets.only(top: 10), child: content),
      actions: [
        for (final action in _appleOrder())
          Builder(
            builder: (button) => CupertinoDialogAction(
              onPressed: action._tap(button),
              isDefaultAction: action.role == AppDialogRole.confirm,
              isDestructiveAction: action.role == AppDialogRole.destructive,
              // The app's red, not the one of iOS.
              textStyle: action.role == AppDialogRole.destructive
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
              child: action.done ? _Done(action.label) : Text(action.label),
            ),
          ),
      ],
    );
  }

  /// Two buttons stand side by side, Cancel on the left. More of them stand
  /// one below the other, and there Cancel is the last.
  Iterable<AppDialogAction> _appleOrder() {
    if (actions.length < 3) return actions;
    bool cancels(AppDialogAction a) => a.role == AppDialogRole.cancel;
    return actions.where((a) => !cancels(a)).followedBy(actions.where(cancels));
  }
}

/// A label with a check mark, for a button of an iPhone alert.
class _Done extends StatelessWidget {
  const _Done(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 4),
          Icon(
            Icons.check,
            size: 18,
            color: DefaultTextStyle.of(context).style.color,
          ),
        ],
      );
}
