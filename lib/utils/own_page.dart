// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/widgets.dart';

/// Closes the page [context] is on: a screen, a dialog or a sheet.
///
/// For a page that closes itself once some work is over, not right at a
/// tap. `Navigator.pop` closes whatever is on top, and by then that can be
/// something else: the preview of a shared drill opens over whichever page
/// is showing (issue #92). A pop would close the preview and leave this
/// page standing, with nothing left to show.
void closeOwnPage(BuildContext context) {
  final navigator = Navigator.of(context);
  final route = ModalRoute.of(context);
  if (route == null || route.isCurrent) {
    navigator.pop();
  } else if (route.isActive) {
    navigator.removeRoute(route);
  }
}

/// Puts [page] in the place of the page [context] is on, below whatever has
/// opened above it meanwhile (see [closeOwnPage]).
void replaceOwnPage(BuildContext context, Route<void> page) {
  final navigator = Navigator.of(context);
  final route = ModalRoute.of(context);
  if (route == null || route.isCurrent) {
    navigator.pushReplacement(page);
  } else if (route.isActive) {
    navigator.replace(oldRoute: route, newRoute: page);
  }
}
