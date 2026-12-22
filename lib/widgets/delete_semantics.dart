// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../i18n/app_localizations.dart';

/// Gives [child], a row that a swipe deletes, a delete action of its own
/// for a screen reader or a switch: a swipe is nothing either can do.
///
/// The action is named "Delete" and comes with the row's other actions (in
/// TalkBack's actions menu, in VoiceOver's actions rotor). Nothing shows on
/// the screen.
class DeleteSemantics extends StatelessWidget {
  const DeleteSemantics({
    super.key,
    required this.onDelete,
    required this.child,
  });

  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Not a node of its own: the action joins the node of the row, the one
    // a screen reader stops at.
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: context.tr('common.delete')): onDelete,
      },
      child: child,
    );
  }
}
