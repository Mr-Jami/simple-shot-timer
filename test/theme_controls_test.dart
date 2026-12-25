// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/run_header.dart';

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

      testWidgets('$name: a slider shows how far it goes, and how far it is',
          (tester) async {
        await show(
          tester,
          Slider(value: 0.5, divisions: 4, onChanged: (_) {}),
        );
        final track = <(RRect, Color)>[];
        final dots = <(Offset, Color)>[];
        expect(
          find.byType(Slider),
          paints
            ..everything((method, arguments) {
              if (method == #drawRRect) {
                track.add((
                  arguments[0] as RRect,
                  (arguments[1] as Paint).color,
                ));
              } else if (method == #drawCircle) {
                dots.add((
                  arguments[0] as Offset,
                  (arguments[2] as Paint).color,
                ));
              }
              return true;
            }),
        );
        track.sort((a, b) => a.$1.left.compareTo(b.$1.left));
        final (_, filled) = track.first;
        final (rest, unfilled) = track.last;
        expect(filled, scheme.primary);

        // On a page, and on the sheet of Timer setup (issue #115).
        for (final around in [
          scheme.surface,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ]) {
          expect(_contrast(Color.alphaBlend(unfilled, around), around), _seen);
        }
        expect(_contrast(unfilled, filled), _seen);
        // The steps still to come are dots on it.
        final (_, step) = dots.firstWhere((dot) => dot.$1.dx > rest.left + 24);
        expect(_contrast(Color.alphaBlend(step, unfilled), unfilled), _seen);
      });

      testWidgets('$name: the line of a run shows how far it is to the beep',
          (tester) async {
        await show(
          tester,
          RunHeader(
            config: DrillConfig.fromSettings(const AppSettings(
              drillMode: DrillMode.par,
              parDurationMs: 2000,
            )),
            elapsedMs: 1000,
            cycle: 1,
            compact: true,
          ),
        );
        Iterable<T> parts<T extends Widget>() => tester.widgetList<T>(
            find.descendant(
                of: find.byType(RunHeader), matching: find.byType(T)));
        final [unfilled, filled] = [
          for (final bar in parts<DecoratedBox>())
            (bar.decoration as BoxDecoration).color!,
        ];
        expect(_contrast(unfilled, scheme.surface), _seen);
        expect(_contrast(filled, unfilled), _seen);
        expect(_contrast(parts<ColoredBox>().single.color, scheme.surface),
            _seen);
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

      testWidgets('$name: the selected segment is clear at a glance',
          (tester) async {
        await show(
          tester,
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('on')),
              ButtonSegment(value: 1, label: Text('off')),
              ButtonSegment(value: 2, icon: Icon(Icons.north_west)),
              ButtonSegment(value: 3, icon: Icon(Icons.north_east)),
            ],
            multiSelectionEnabled: true,
            selected: const {0, 2},
            onSelectionChanged: (_) {},
          ),
        );
        Color fill(Finder content) =>
            tester
                .widget<Material>(find
                    .ancestor(of: content, matching: find.byType(Material))
                    .first)
                .color ??
            Colors.transparent;
        Color text(String label) =>
            DefaultTextStyle.of(tester.element(find.text(label))).style.color!;
        Color icon(IconData icon) =>
            IconTheme.of(tester.element(find.byIcon(icon))).color!;

        // On a page, and on the sheet the export's selectors are on.
        for (final around in [scheme.surface, scheme.surfaceContainerHigh]) {
          for (final (content, color) in [
            (find.text('on'), text('on')),
            (find.byIcon(Icons.north_west), icon(Icons.north_west)),
          ]) {
            expect(_contrast(fill(content), around), greaterThan(7));
            expect(_contrast(color, fill(content)), greaterThan(7));
          }
          for (final (content, color) in [
            (find.text('off'), text('off')),
            (find.byIcon(Icons.north_east), icon(Icons.north_east)),
          ]) {
            expect(fill(content).a, 0);
            expect(_contrast(color, around), greaterThan(7));
          }
        }
      });
    }
  }
}
