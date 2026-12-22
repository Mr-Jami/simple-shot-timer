// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/history_provider.dart';

/// How long a snack bar offers Undo.
const undoWindow = Duration(seconds: 5);

/// Says [text] in a snack bar that offers Undo, in place of any snack bar
/// that shows or waits: an Undo offered before is over, and this one must
/// not wait its turn behind another message.
///
/// The bar goes after [undoWindow]. With a screen reader or a switch it
/// stays until it is dismissed: reaching Undo takes longer with either.
void showUndoSnack(
  ScaffoldMessengerState messenger, {
  required String text,
  required VoidCallback onUndo,
}) {
  final context = messenger.context;
  // Undo stands beside the text, on a bar of one line. Left to itself,
  // Flutter puts a label as long as "Rückgängig" below the text, on a bar
  // twice as high that covers twice as much. Only with text much larger
  // than usual Undo goes below: beside it the text would have so little
  // room that it breaks inside a word.
  final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(text),
      duration: undoWindow,
      persist: MediaQuery.accessibleNavigationOf(context),
      actionOverflowThreshold: largeText ? 0 : 1,
      action: SnackBarAction(
        label: context.tr('common.undo'),
        onPressed: onUndo,
      ),
    ));
}

/// Says [text] in place of any snack bar that shows or waits. For what
/// went wrong with a delete or its Undo: the Undo that may still show
/// offers something that did not happen.
void showInPlace(ScaffoldMessengerState messenger, String text) {
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Deletes the saved string [id] and offers Undo (issue #117). No question
/// is asked first: the Undo stands in for it.
///
/// The string is out of History before this returns. Everything that is
/// needed later is taken from [context] and [ref] now, so the page may close
/// right after the call, as Review does. The snack bar then shows on the
/// page below.
void deleteStringWithUndo(BuildContext context, WidgetRef ref, int id) {
  final history = ref.read(historyProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  final deleteFailed = context.tr('history.deleteFailed');
  final undoFailed = context.tr('history.undoFailed');

  final deleted = history.delete(id);
  showUndoSnack(
    messenger,
    text: context.tr('history.stringDeleted'),
    onUndo: () async {
      try {
        await history.restore(id);
      } on Exception {
        showInPlace(messenger, undoFailed);
      }
    },
  );
  unawaited(() async {
    try {
      await deleted;
    } on Exception {
      // The string is back in the list, and there is nothing to undo.
      showInPlace(messenger, deleteFailed);
    }
  }());
}
