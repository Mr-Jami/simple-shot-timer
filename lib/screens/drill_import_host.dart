// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/drill_import.dart';
import '../providers/app_busy_provider.dart';
import '../providers/drill_inbox_provider.dart';
import 'drill_import_sheet.dart';

/// Brings a shared drill from the inbox to the screen (issue #92), over
/// whatever page is open.
///
/// It waits for the app to be idle. A link that arrives during a string,
/// between two drills of a playlist or during a video export shows nothing
/// at all, not even a notice: a notice would sit on the STOP button. The
/// run is not stopped, reset or left; the preview opens when it is over.
///
/// One preview at a time. A newer code that arrives while it is open takes
/// over the same sheet (see [DrillImportSheet]).
class DrillImportHost extends ConsumerStatefulWidget {
  const DrillImportHost({
    super.key,
    required this.onSaved,
    required this.onFailed,
    required this.child,
  });

  /// Called after a shared drill or playlist was saved.
  final void Function(ImportPlan saved) onSaved;

  /// Called after one could not be saved.
  final VoidCallback onFailed;
  final Widget child;

  @override
  ConsumerState<DrillImportHost> createState() => _DrillImportHostState();
}

class _DrillImportHostState extends ConsumerState<DrillImportHost> {
  var _open = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(drillInboxProvider, (_, __) => _show());
    ref.listenManual(appBusyProvider, (_, __) => _show());
    // The link the app was started with is in the inbox before this is.
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  void _show() {
    if (!mounted || _open) return;
    if (ref.read(drillInboxProvider) == null || ref.read(appBusyProvider)) {
      return;
    }
    _open = true;
    showModalBottomSheet<void>(
      context: context,
      // As tall as a playlist's drills need, up to the cap the sheet sets.
      isScrollControlled: true,
      builder: (_) => DrillImportSheet(
        onSaved: widget.onSaved,
        onFailed: widget.onFailed,
      ),
    ).whenComplete(() {
      _open = false;
      // One that came in while this one was closing.
      _show();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
