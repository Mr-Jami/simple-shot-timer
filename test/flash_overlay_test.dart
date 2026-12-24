// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/flash_overlay.dart';

Widget _host(int trigger, {bool reducedMotion = false, ThemeData? theme}) =>
    MaterialApp(
      theme: theme,
      home: RepaintBoundary(
        key: _screen,
        child: FlashOverlay(
          trigger: trigger,
          reducedMotion: reducedMotion,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );

const _screen = ValueKey('screen');

Finder _visibleSignal() => find.descendant(
      of: find.byType(FlashOverlay),
      matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity > 0),
    );

/// Turns on Android's "Remove animations", the setting that makes the shell
/// ask for the ring. Flutter then also cuts the duration of animations to
/// 5%.
void _removeAnimations(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// The colours on screen in the middle of the page and at its edge.
Future<({Color middle, Color edge})> _shown(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(_screen))
          .toImage();
      final rgba = (await image.toByteData())!;
      final (width, height) = (image.width, image.height);
      image.dispose();
      Color at(int x, int y) {
        final i = (y * width + x) * 4;
        return Color.fromARGB(
            255, rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2));
      }

      return (middle: at(width ~/ 2, height ~/ 2), edge: at(4, height ~/ 2));
    }))!;

/// WCAG contrast ratio: 1 for two equal colours, 21 for black and white.
double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  testWidgets('a higher trigger plays one pulse', (tester) async {
    await tester.pumpWidget(_host(3));
    expect(_visibleSignal(), findsNothing);

    await tester.pumpWidget(_host(4));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_visibleSignal(), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 400));
    expect(_visibleSignal(), findsNothing);
  });

  testWidgets('a lower trigger (counter reset for a new run) does not flash',
      (tester) async {
    await tester.pumpWidget(_host(7));
    await tester.pumpWidget(_host(0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_visibleSignal(), findsNothing);
  });

  for (final brightness in Brightness.values) {
    for (final highContrast in [false, true]) {
      final name =
          '${brightness.name} theme${highContrast ? ', high contrast' : ''}';
      final theme = buildAppTheme(brightness, highContrast: highContrast);

      testWidgets('$name: the pulse is seen on the page', (tester) async {
        await tester.pumpWidget(_host(1, theme: theme));
        final page = (await _shown(tester)).middle;
        expect(page, theme.colorScheme.surface);

        await tester.pumpWidget(_host(2, theme: theme));
        await tester.pump(const Duration(milliseconds: 120));
        final peak = await _shown(tester);
        expect(_contrast(peak.middle, page), greaterThan(2.9));
        expect(peak.edge, peak.middle, reason: 'covers the whole screen');

        await tester.pumpAndSettle();
        expect((await _shown(tester)).middle, page);
      });

      testWidgets('$name: the reduced-motion ring is seen on the page',
          (tester) async {
        _removeAnimations(tester);
        await tester.pumpWidget(_host(1, theme: theme, reducedMotion: true));
        await tester.pumpWidget(_host(2, theme: theme, reducedMotion: true));
        await tester.pump(const Duration(milliseconds: 100));
        final peak = await _shown(tester);
        expect(
            _contrast(peak.edge, theme.colorScheme.surface), greaterThan(2.9));
        expect(peak.middle, theme.colorScheme.surface);
      });
    }
  }

  testWidgets('reduced motion draws an edge ring instead of a fill',
      (tester) async {
    _removeAnimations(tester);
    await tester.pumpWidget(_host(1, reducedMotion: true));
    await tester.pumpWidget(_host(2, reducedMotion: true));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_visibleSignal(), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FlashOverlay),
        matching: find.byType(ColoredBox),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(FlashOverlay),
        matching: find.byType(DecoratedBox),
      ),
      findsOneWidget,
    );

    await tester.pump(const Duration(milliseconds: 60));
    expect(_visibleSignal(), findsNothing);
  });
}
