// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A list that is put in order by holding a row and moving it (issue #108):
/// the saved drills, the playlists, and the drills of a playlist.
///
/// A row lifts off the list with a tick after a hold, the rows around it
/// make room while it is moved, and where it is let go is where it stays.
/// [onMove] is told at once: there is no edit mode and nothing to confirm.
/// A tap, and a swipe that scrolls, do what they do in any list. For screen
/// readers every row brings the actions that move it up, down, to the start
/// and to the end.
class HoldToMoveList extends StatelessWidget {
  const HoldToMoveList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.onMove,
    this.header,
  });

  final int itemCount;

  /// Builds the row at an index: a [HoldToMoveRow] under a key that tells
  /// its entry from the others.
  final IndexedWidgetBuilder itemBuilder;

  /// Called with the place a row was at and the place it has afterwards.
  final void Function(int from, int to) onMove;

  /// Scrolls with the list, above its first row.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      // The rows say where a hold moves them (HoldToMoveRow). Left to
      // itself the list would do that only on a phone, and put a handle of
      // its own on every row anywhere else.
      buildDefaultDragHandles: false,
      header: header,
      itemCount: itemCount,
      itemBuilder: itemBuilder,
      onReorderStart: (_) => HapticFeedback.mediumImpact(),
      // Flutter counts the target with the moved row still in the list.
      onReorder: (from, to) => onMove(from, to > from ? to - 1 : to),
      proxyDecorator: _lifted,
      // Room to drop a row below the last one.
      footer: const SizedBox(height: 16),
    );
  }

  /// The row while it is in the air: on a surface of its own with an edge,
  /// as the menus have. A shadow alone shows on the light theme only; on a
  /// black page the lifted row would look like the rows under it.
  static Widget _lifted(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final scheme = Theme.of(context).colorScheme;
        final lift = Curves.easeInOut.transform(animation.value);
        return Material(
          elevation: 6 * lift,
          color: Color.lerp(scheme.surface, scheme.surfaceContainerHigh, lift),
          shape: Border.symmetric(
            horizontal: BorderSide(
              color: scheme.outline.withValues(alpha: lift),
            ),
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// One row of a [HoldToMoveList], with the line that parts it from the
/// next. Holding [child] moves the row, wherever on it the hold starts.
class HoldToMoveRow extends StatelessWidget {
  const HoldToMoveRow({
    super.key,
    required this.index,
    required this.child,
    this.handle = false,
  });

  /// The row's place in the list.
  final int index;

  final Widget child;

  /// Whether the row ends in a handle that moves it without the wait. The
  /// handle is also what shows that the rows can be moved, for a list that
  /// has nothing else to say so.
  final bool handle;

  @override
  Widget build(BuildContext context) {
    // A button's tooltip waits for a hold as well, and would take it from
    // the row. Inside a row the tooltips give that up; they keep naming
    // their buttons to a screen reader and under a mouse.
    final held = TooltipTheme(
      data: TooltipTheme.of(context).copyWith(
        triggerMode: TooltipTriggerMode.manual,
      ),
      child: ReorderableDelayedDragStartListener(index: index, child: child),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (handle)
          Row(
            children: [
              Expanded(child: held),
              // Beside what is held, not inside it: there both would
              // answer the same touch, each with a drag of its own.
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.drag_handle),
                ),
              ),
            ],
          )
        else
          held,
        const Divider(height: 1),
      ],
    );
  }
}
