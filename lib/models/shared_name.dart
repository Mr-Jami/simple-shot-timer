// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:characters/characters.dart';

import 'custom_drill.dart';
import 'shared_text.dart';

/// The rules for a drill or playlist name that travels in a shared code
/// (issue #92). Such a name comes from a stranger and is shown in the
/// preview, the Drills tab, the Timer chip, snackbars and dialogs, so it
/// may hold only what a reader can see: one line of [SharedText], no longer
/// than a name gets.
///
/// The side that shares makes a name fit with [clean]; the side that
/// imports takes a name only if [isValid] and never repairs one.
abstract final class SharedName {
  /// Whether [name] may travel as it is: it shows something, is written as
  /// the name dialog would store it, has at most
  /// [CustomDrill.maxNameLength] characters as a reader counts them, and
  /// nothing in it that is invisible, steers the text direction or has no
  /// agreed meaning.
  static bool isValid(String name) =>
      SharedText.isValid(name) &&
      name.characters.length <= CustomDrill.maxNameLength;

  /// [raw] with everything [isValid] refuses taken out and cut to the
  /// longest length it allows. The result is valid, or empty when nothing
  /// of the name is left.
  static String clean(String raw) {
    final cut = SharedText.clean(raw)
        .characters
        .take(CustomDrill.maxNameLength)
        .toString();
    // The cut can end on a space.
    final name = CustomDrill.normalizeName(cut);
    return SharedText.showsSomething(name) ? name : '';
  }
}
