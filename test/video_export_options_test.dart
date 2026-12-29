// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/video_export_provider.dart';
import 'package:simple_shot_timer/screens/video_export_options.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';

import 'roboto.dart';

void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs are far wider
  // than real text.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  /// The options and their buttons on a phone 360 wide, for a clip that is
  /// [tallFrame] or not, once a tap on Save counts. Gives the settings as
  /// they are now, what was stored, and the exports asked for.
  Future<
      ({
        AppSettings Function() settings,
        AppSettings Function() stored,
        List<(ExportTarget, Rect)> exports,
      })> openOptions(
    WidgetTester tester, {
    required bool tallFrame,
    Map<String, Object> saved = const {},
    String language = 'en',
    double textScale = 1,
    bool justOpened = false,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    final exports = <(ExportTarget, Rect)>[];
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.dark, highContrast: false),
        locale: Locale(language),
        supportedLocales: [for (final l in kSupportedAppLocales) l.locale],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: ExportOptions(
                      stringMs: 12400, wholeMs: 161000, tallFrame: tallFrame),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: ExportButtons(
                    onExport: (target, button) =>
                        exports.add((target, button))),
              ),
            ],
          ),
        ),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0;
        find.byType(ExportButtons).evaluate().isEmpty && i < 200;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    if (!justOpened) await tester.pump(kDoubleTapTimeout);
    return (
      settings: () => container.read(settingsProvider),
      stored: () => SettingsService(prefs).load(),
      exports: exports,
    );
  }

  final share = find.widgetWithText(OutlinedButton, 'Share');
  final clear = find.widgetWithText(
      SwitchListTile, 'Keep clear of Reels and TikTok buttons');

  testWidgets('its choices are kept, and Save and Share say where they are',
      (tester) async {
    final options = await openOptions(tester, tallFrame: false);

    expect(find.text('String · 0:12'), findsOneWidget);
    await tester.tap(find.text('Whole video · 2:41'));
    await tester.tap(find.byTooltip('Bottom right'));
    await tester.tap(find.text('Full'));
    // The end card's, the only switch for a clip that isn't tall.
    expect(clear, findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final settings = options.settings();
    expect(settings.hudCorner, HudCorner.bottomRight);
    expect(settings.hudStyle, HudStyle.full);
    expect(settings.hudEndCard, isFalse);
    expect(settings.hudClearOfButtons, isFalse);
    expect(settings.exportWholeVideo, isTrue);

    final save = find.widgetWithText(FilledButton, 'Save to Photos');
    await tester.tap(save);
    await tester.tap(share);
    // For the share sheet to point at, on an iPad.
    expect(options.exports, [
      (ExportTarget.photos, tester.getRect(save)),
      (ExportTarget.share, tester.getRect(share)),
    ]);
  });

  testWidgets(
      'the second tap of a double tap on Export video, where Save comes up, '
      'starts no export', (tester) async {
    final options =
        await openOptions(tester, tallFrame: false, justOpened: true);
    await tester.tap(find.text('Save to Photos'));
    expect(options.exports, isEmpty);
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(find.text('Save to Photos'));
    expect(options.exports, hasLength(1));
  });

  for (final language in kSupportedAppLocales.map((l) => l.code)) {
    testWidgets('in $language nothing is cut off or shrunk, and it is low',
        (tester) async {
      await openOptions(tester, tallFrame: true, language: language);
      expect(tester.takeException(), isNull);
      for (final box in tester.renderObjectList<RenderFittedBox>(
          find.descendant(
              of: find.byType(ExportOptions),
              matching: find.byType(FittedBox)))) {
        expect(box.child!.size.width, lessThanOrEqualTo(box.size.width + 0.5));
      }
      // Save and Share take one line each.
      for (final name in tester.renderObjectList<RenderParagraph>(
          find.descendant(
              of: find.byType(ExportButtons),
              matching: find.byType(RichText)))) {
        expect(name.size.height, lessThan(30));
      }
      // The rest of a 780 dp phone is the video's.
      expect(tester.getSize(find.byType(ExportOptions)).height,
          lessThanOrEqualTo(260));
    });
  }

  testWidgets('with the largest text the names stand above, nothing overflows',
      (tester) async {
    await openOptions(tester, tallFrame: true, language: 'ru', textScale: 2);
    expect(tester.takeException(), isNull);
    final name = tester.getRect(find.text('Наложение'));
    final selector = tester.getRect(find.byType(SegmentedButton<HudStyle>));
    expect(selector.top, greaterThanOrEqualTo(name.bottom));
    expect(selector.left, name.left);
  });

  testWidgets('a screen reader finds each selector under its name, once',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await openOptions(tester, tallFrame: false);
    for (final name in ['Length', 'Overlay', 'Corner']) {
      expect(find.bySemanticsLabel(name), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('what is selected stands out in all three selectors',
      (tester) async {
    await openOptions(tester, tallFrame: false);

    Color? fill(Finder segment) => tester
        .widget<Material>(
            find.descendant(of: segment, matching: find.byType(Material)).first)
        .color;
    Finder named(String label) => find.ancestor(
        of: find.text(label), matching: find.bySubtype<TextButton>());
    final corner = find.byTooltip('Bottom right');

    // White on the dark page, as the Drills tab's switch; the rest clear.
    expect(fill(named('String · 0:12')), Colors.white);
    expect(fill(named('Whole video · 2:41')), isNot(Colors.white));
    expect(fill(named('Full')), isNot(Colors.white));
    expect(fill(corner), isNot(Colors.white));
    await tester.tap(find.text('Full'));
    await tester.tap(corner);
    await tester.pumpAndSettle();
    expect(fill(named('Full')), Colors.white);
    expect(fill(corner), Colors.white);
  });

  testWidgets(
      'a tall clip can keep clear of the apps\' buttons: off at first, and '
      'the choice is kept', (tester) async {
    final options = await openOptions(tester, tallFrame: true);

    expect(tester.widget<SwitchListTile>(clear).value, isFalse);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(clear).value, isTrue);
    expect(options.settings().hudClearOfButtons, isTrue);
    // The end card's switch is another one.
    expect(options.settings().hudEndCard, isTrue);
    expect(options.stored().hudClearOfButtons, isTrue);
  });

  testWidgets('the choice stays on, unseen, for a clip that isn\'t tall',
      (tester) async {
    final options = await openOptions(tester,
        tallFrame: false, saved: {'flutter.video_hud_clear_of_buttons': true});

    expect(clear, findsNothing);
    await tester.tap(find.text('Full'));
    await tester.pumpAndSettle();
    expect(options.stored().hudClearOfButtons, isTrue);
  });
}
