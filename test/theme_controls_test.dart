// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';

/// WCAG contrast ratio: 1 for two equal colours, 21 for black and white.
double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// What a control and the parts of it need to be seen (WCAG 1.4.11).
final _seen = greaterThanOrEqualTo(3.0);

/// What a control says about its state (on, off, can't be used) has to be
/// seen in every theme, with the colours the app's theme gives it.
void main() {
  for (final brightness in Brightness.values) {
    for (final highContrast in [false, true]) {
      final name =
          '${brightness.name} theme${highContrast ? ', high contrast' : ''}';
      final theme = buildAppTheme(brightness, highContrast: highContrast);
      final scheme = theme.colorScheme;

      Future<void> show(WidgetTester tester, Widget control) =>
          tester.pumpWidget(MaterialApp(
            theme: theme,
            home: Scaffold(body: Center(child: control)),
          ));

      test('$name: the outline is seen on every surface', () {
        final surfaces = {
          'surface': scheme.surface,
          'surfaceContainerLow': scheme.surfaceContainerLow,
          'surfaceContainer': scheme.surfaceContainer,
          'surfaceContainerHigh': scheme.surfaceContainerHigh,
          'surfaceContainerHighest': scheme.surfaceContainerHighest,
        };
        surfaces.forEach((role, color) {
          expect(_contrast(scheme.outline, color), _seen, reason: role);
        });
      });

      testWidgets('$name: a switch that is off does not look locked',
          (tester) async {
        Future<Color> thumb({required bool enabled}) async {
          await show(
            tester,
            Switch(value: false, onChanged: enabled ? (_) {} : null),
          );
          await tester.pumpAndSettle();
          final colors = <Color>[];
          expect(
            find.byType(Switch),
            paints
              ..everything((method, arguments) {
                if (method == #drawRRect) {
                  colors.add((arguments[1] as Paint).color);
                }
                return true;
              }),
          );
          // The thumb is painted last, over the track and its edge.
          return Color.alphaBlend(colors.last, scheme.surface);
        }

        final off = await thumb(enabled: true);
        expect(_contrast(off, scheme.surfaceContainerHighest),
            greaterThanOrEqualTo(4.5));
        final locked = await thumb(enabled: false);
        expect(_contrast(off, scheme.surface),
            greaterThan(1.5 * _contrast(locked, scheme.surface)));
      });

      testWidgets('$name: a chip that can\'t be picked has the fainter edge',
          (tester) async {
        await show(
          tester,
          Wrap(children: [
            ChoiceChip(
              label: const Text('free'),
              selected: false,
              onSelected: (_) {},
            ),
            const ChoiceChip(label: Text('locked'), selected: false),
          ]),
        );
        Color edge(String label) {
          final shape = tester
              .widget<Material>(find.descendant(
                of: find.widgetWithText(ChoiceChip, label),
                matching: find.byType(Material),
              ))
              .shape! as OutlinedBorder;
          return shape.side.color;
        }

        final free = _contrast(edge('free'), scheme.surface);
        expect(free, _seen);
        expect(
            free, greaterThan(1.5 * _contrast(edge('locked'), scheme.surface)));
      });
    }
  }
}
