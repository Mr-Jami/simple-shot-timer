// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// The drill editor (issue #107) and the ways into it on a small phone with
/// large text, in every language: nothing may overflow, and Save must be on
/// screen. Measured in Roboto, like nav_label_fit_test.

/// A drill that shows every control a drill can have at once.
const _busy = AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.random,
  parDurationMs: 2500,
  parRepeatCount: 12,
  parIntervalMs: 4000,
);
final _par = DrillConfig.fromSettings(_busy);
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  delayMode: DelayMode.fixed,
  stageDurationMs: 180000,
));
final _standard = DrillConfig.fromSettings(const AppSettings());

/// As long as a name gets, in wide letters.
const _longName = 'WWWWWWWWWW MMMMMMMMMM WWWWWWWWWW MMMMMMM';

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  Future<void> pump(
    WidgetTester tester,
    String code, {
    required AppSettings settings,
    required List<CustomDrill> drills,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.save(settings);
    await service.saveDrills(drills);
    await service.savePlaylists(const [
      DrillPlaylist(id: 1, name: _longName, drillIds: [1]),
    ]);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    final container = TimerHarness(prefs).container;
    var loaded = false;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.dark, highContrast: false),
        locale: Locale(code),
        supportedLocales: [
          for (final l in kSupportedAppLocales) Locale(l.code)
        ],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(builder: (context) {
          // Localizations keeps building with the previous language until
          // the new one has loaded.
          loaded = context.dateLocale == code;
          return const Scaffold(body: CustomDrillsScreen());
        }),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; !loaded && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(loaded, isTrue, reason: '$code did not load');
    await tester.pumpAndSettle();
  }

  /// Whether the whole of [finder]'s one widget is on the screen.
  void expectOnScreen(WidgetTester tester, Finder finder, String what) {
    expect(finder, findsOneWidget, reason: what);
    final box = tester.getRect(finder);
    expect(
      const Rect.fromLTWH(0, 0, 360, 640).contains(box.topLeft) &&
          // A row is as wide as the screen: its right edge is the screen's.
          const Rect.fromLTWH(0, 0, 360.1, 640.1).contains(box.bottomRight),
      isTrue,
      reason: '$what at $box is not whole on a 360 x 640 screen',
    );
  }

  // The tab is there, if out of sight, while a page lies over it.
  String t(WidgetTester tester, String key) => AppLocalizations.of(
        tester.element(find.byType(CustomDrillsScreen, skipOffstage: false)),
      ).t(key);

  /// The title of the page can be read to its end (issue #132), next to
  /// Save.
  void expectTitle(WidgetTester tester, String key, String what) {
    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text(t(tester, key)),
    );
    expectOnScreen(tester, title, what);
    final text = tester.renderObject<RenderParagraph>(title);
    expect(text.didExceedMaxLines, isFalse, reason: '$what is cut off');
    expect(
        tester.getRect(title).right,
        lessThan(tester.getRect(find.text(t(tester, 'common.save'))).left),
        reason: what);
  }

  /// Scrolls the editor from its top to its last control and back, with a
  /// look for an overflow at every stop: its rows are built as they come
  /// into view.
  Future<void> walk(WidgetTester tester, String what) async {
    expect(tester.takeException(), isNull, reason: '$what: top');
    // The pages under the editor are out of sight, so this is its list.
    final position = tester
        .state<ScrollableState>(find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first)
        .position;
    for (var at = 120.0; at < position.maxScrollExtent; at += 120) {
      position.jumpTo(at);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$what: at $at');
    }
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '$what: end');
    expectOnScreen(tester, find.text(t(tester, 'settings.sensitivity')),
        '$what: Sensitivity');
    position.jumpTo(0);
    await tester.pump();
  }

  for (final locale in kSupportedAppLocales) {
    final code = locale.code;

    testWidgets('$code: a new and an edited drill fit a small screen',
        (tester) async {
      await pump(
        tester,
        code,
        settings: _busy,
        drills: [
          CustomDrill(id: 1, name: _longName, config: _stage),
          CustomDrill(id: 2, name: 'Stage', config: _stage),
        ],
      );

      // New drill, from the button in the heading.
      await tester.tap(find.byTooltip(t(tester, 'drills.new')));
      await tester.pumpAndSettle();
      expectTitle(tester, 'drills.new', '$code: title (new)');
      expectOnScreen(
          tester, find.text(t(tester, 'common.save')), '$code: Save (new)');
      await walk(tester, '$code: new drill');
      // A name as long as it gets, and taken: the line under the field.
      await tester.enterText(find.byType(TextField), _longName);
      await tester.pump();
      expect(find.text(t(tester, 'drills.nameExists')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: taken name');
      // Closed with a change: the question and its two answers fit.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: discard');
      expectOnScreen(tester, find.text(t(tester, 'common.keepEditing')),
          '$code: Keep editing');
      expectOnScreen(
          tester, find.text(t(tester, 'common.discard')), '$code: Discard');
      await tester.tap(find.text(t(tester, 'common.discard')));
      await tester.pumpAndSettle();

      // Edit, from the drill's menu: the button that takes the settings
      // over is there, first greyed in no language.
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: menu');
      await tester.tap(find.text(t(tester, 'common.edit')));
      await tester.pumpAndSettle();
      expectTitle(tester, 'drills.editTitle', '$code: title (edit)');
      expectOnScreen(
          tester, find.text(t(tester, 'common.save')), '$code: Save (edit)');
      final use = find.text(t(tester, 'drills.useCurrentSettings'));
      expectOnScreen(tester, use, '$code: Use current settings');
      await walk(tester, '$code: stage drill');
      await tester.tap(use);
      await tester.pumpAndSettle();
      // Now every control of a Par drill with its rests is on the page.
      expect(find.text(t(tester, 'settings.parInterval'), skipOffstage: false),
          findsOneWidget);
      await walk(tester, '$code: par drill');
      await tester.tap(find.text(t(tester, 'common.save')));
      await tester.pumpAndSettle();
      // What it says it did fits too.
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: updated');
    });

    testWidgets('$code: the question about playlists that skip a drill fits',
        (tester) async {
      await pump(
        tester,
        code,
        settings: _busy,
        drills: [CustomDrill(id: 1, name: _longName, config: _stage)],
      );
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'common.edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'enums.drillMode.standard')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'common.save')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: question');
      Finder inDialog(String text) => find.descendant(
          of: find.byType(AlertDialog), matching: find.text(text));
      expectOnScreen(tester, inDialog(t(tester, 'drills.saveStandardTitle')),
          '$code: title');
      expectOnScreen(
          tester,
          inDialog(t(tester, 'drills.saveStandardBody')
              .replaceFirst('{count}', '1')),
          '$code: body');
      expectOnScreen(tester, inDialog(t(tester, 'common.keepEditing')),
          '$code: Keep editing');
      expectOnScreen(tester, inDialog(t(tester, 'common.save')), '$code: Save');

      // In the largest text it may have to scroll, but no word is cut off
      // and both answers stay on the screen.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      final body = tester.renderObject<RenderParagraph>(inDialog(
          t(tester, 'drills.saveStandardBody').replaceFirst('{count}', '1')));
      expect(
        body.size.height,
        greaterThanOrEqualTo(body.getMaxIntrinsicHeight(body.size.width)),
        reason: '$code: the text is cut off',
      );
      expectOnScreen(tester, inDialog(t(tester, 'common.keepEditing')),
          '$code: Keep editing, large');
      expectOnScreen(
          tester, inDialog(t(tester, 'common.save')), '$code: Save, large');
    });

    testWidgets('$code: the New drill row and its editor fit in a playlist',
        (tester) async {
      await pump(
        tester,
        code,
        settings: const AppSettings(),
        drills: [
          CustomDrill(id: 1, name: _longName, config: _par),
          CustomDrill(id: 2, name: 'Free fire', config: _standard),
        ],
      );
      await tester.tap(find.text(t(tester, 'playlists.title')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_longName));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'playlists.addDrill')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: sheet');
      expectOnScreen(
          tester, find.text(t(tester, 'common.done')), '$code: Done');
      final row = find.widgetWithText(ListTile, t(tester, 'drills.new'));
      expectOnScreen(tester, row, '$code: New drill row');

      // The editor from there says why Standard is greyed out.
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(
          find.text(t(tester, 'playlists.standardExcluded')), findsOneWidget);
      expectOnScreen(tester, find.text(t(tester, 'common.save')),
          '$code: Save (playlist)');
      await walk(tester, '$code: drill for a playlist');
      await tester.enterText(find.byType(TextField), 'Reload');
      await tester.pump();
      await tester.tap(find.text(t(tester, 'common.save')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: back on sheet');
      expectOnScreen(
          tester, find.text(t(tester, 'common.done')), '$code: Done again');
    });

    testWidgets('$code: a sheet with no drill to add points to the row',
        (tester) async {
      await pump(
        tester,
        code,
        settings: const AppSettings(),
        drills: [CustomDrill(id: 1, name: _longName, config: _standard)],
      );
      await tester.tap(find.text(t(tester, 'playlists.title')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_longName));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'playlists.addDrill')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: empty sheet');
      expect(find.text(t(tester, 'playlists.noEligible')), findsOneWidget);
      expectOnScreen(
          tester,
          find.widgetWithText(ListTile, t(tester, 'drills.new')),
          '$code: New drill row');
      expectOnScreen(
          tester, find.text(t(tester, 'common.done')), '$code: Done');
    });
  }

  testWidgets('the empty Drills tab fits in every language', (tester) async {
    for (final locale in kSupportedAppLocales) {
      await pump(tester, locale.code, settings: _busy, drills: const []);
      expect(tester.takeException(), isNull, reason: locale.code);
      expect(find.text(t(tester, 'drills.empty')), findsOneWidget);
      expectOnScreen(
          tester,
          find.widgetWithText(FilledButton, t(tester, 'drills.new')),
          '${locale.code}: New drill');
      // A fresh tree for the next language.
      await tester.pumpWidget(const SizedBox());
    }
  });
}
