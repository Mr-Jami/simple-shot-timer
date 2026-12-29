// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Finds and moves the drill controls in a widget test, wherever they are
// shown: in Timer setup (issue #115) and in the drill editor (issue #107).

/// The choice chip that says [label].
Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

/// The row of the slider called [label].
Finder row(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(ListTile));

/// The value the row of [label] shows.
Finder readout(String label, String value) =>
    find.descendant(of: row(label), matching: find.text(value));

/// Picks the chip that says [label].
Future<void> pick(WidgetTester tester, String label) async {
  await tester.tap(chip(label));
  await tester.pumpAndSettle();
}

/// Moves the slider of [label] to [value], as a drag that ends there does.
Future<void> slide(WidgetTester tester, String label, double value) async {
  tester
      .widget<Slider>(
        find.descendant(of: row(label), matching: find.byType(Slider)),
      )
      .onChanged!(value);
  await tester.pumpAndSettle();
}
