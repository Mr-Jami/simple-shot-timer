// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_code.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_link.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';
import 'package:simple_shot_timer/providers/drill_inbox_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/screens/drill_import_host.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// The sheets and the dialog of sharing (issue #92) on a small phone with
/// large text, in every language: nothing may overflow, and the button that
/// adds must be on screen. Measured in Roboto, like nav_label_fit_test.

final _par = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.random,
  parDurationMs: 2500,
  parRepeatCount: 12,
  parIntervalMs: 4000,
));
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  delayMode: DelayMode.fixed,
  stageDurationMs: 180000,
));

/// As long as a name gets, in wide letters.
const _longName = 'WWWWWWWWWW MMMMMMMMMM WWWWWWWWWW MMMMMMM';

/// As long as notes get (issue #108): twenty lines, 500 characters.
final _longNotes = [
  for (var i = 1; i <= 20; i++)
    'Station ${i.toString().padLeft(2, '0')}: two targets',
  'x' * 20,
].join('\n');

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  Future<ProviderContainer> pump(WidgetTester tester, String code) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            SystemChannels.platform, (call) async => null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.saveDrills([
      CustomDrill(id: 1, name: _longName, config: _par),
      CustomDrill(id: 2, name: 'Stage', config: _stage),
    ]);
    await service.savePlaylists([
      DrillPlaylist(
        id: 1,
        name: _longName,
        notes: _longNotes,
        drillIds: const [1, 2, 1, 2, 1, 2, 1, 2, 1, 2],
        breakSeconds: 120,
      ),
    ]);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    final container = TimerHarness(prefs, overrides: [
      shareTextProvider.overrideWithValue((text, {subject, origin}) async {}),
    ]).container;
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
          return DrillImportHost(
            onSaved: (_) {},
            onFailed: () {},
            child: const Scaffold(body: CustomDrillsScreen()),
          );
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
    return container;
  }

  /// Whether the whole of [finder]'s one widget is on the screen.
  void expectOnScreen(WidgetTester tester, Finder finder, String what) {
    expect(finder, findsOneWidget, reason: what);
    final box = tester.getRect(finder);
    expect(
      const Rect.fromLTWH(0, 0, 360, 640).contains(box.topLeft) &&
          const Rect.fromLTWH(0, 0, 360, 640.1).contains(box.bottomRight),
      isTrue,
      reason: '$what at $box is not whole on a 360 x 640 screen',
    );
  }

  // The tab is there, if out of sight, while a page lies over it.
  String t(WidgetTester tester, String key) => AppLocalizations.of(
        tester.element(find.byType(CustomDrillsScreen, skipOffstage: false)),
      ).t(key);

  for (final locale in kSupportedAppLocales) {
    final code = locale.code;

    testWidgets('$code: the previews keep their button on a small screen',
        (tester) async {
      final container = await pump(tester, code);
      final inbox = container.read(drillInboxProvider.notifier);

      // A drill whose name is taken: the longest note there is.
      inbox.receiveCode(DrillCode.encodeDrill(
        SharedDrill(name: _longName, config: _stage),
      )!);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: renamed drill');
      expectOnScreen(tester, find.text(t(tester, 'import.addDrill')),
          '$code: Add to my drills');
      expectOnScreen(
          tester, find.text(t(tester, 'common.cancel')), '$code: Cancel');
      await tester.tap(find.text(t(tester, 'common.cancel')));
      await tester.pumpAndSettle();

      // A full playlist: its list scrolls, the button stays.
      inbox.receiveCode(DrillCode.encodePlaylist(SharedPlaylist(
        name: 'Match day routine for the long range',
        autoPlay: true,
        breakSeconds: 120,
        drills: [
          for (var i = 0; i < DrillPlaylist.maxDrills; i++)
            SharedDrill(name: 'Station ${i + 1} of the day', config: _par),
        ],
      ))!);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: playlist');
      expectOnScreen(tester, find.text(t(tester, 'import.addPlaylist')),
          '$code: Add to my playlists');
      await tester.tap(find.text(t(tester, 'common.cancel')));
      await tester.pumpAndSettle();

      // The same with notes as long as they get: they scroll with the
      // list, and the button stays.
      expect(_longNotes.length, DrillPlaylist.maxNotesLength);
      inbox.receiveCode(DrillCode.encodePlaylist(SharedPlaylist(
        name: _longName,
        notes: _longNotes,
        autoPlay: true,
        breakSeconds: 120,
        drills: [
          for (var i = 0; i < DrillPlaylist.maxDrills; i++)
            SharedDrill(name: 'Station ${i + 1} of the day', config: _par),
        ],
      ))!);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: '$code: playlist with notes');
      expect(find.text(_longNotes), findsOneWidget);
      // Cut to their first lines; opened, they scroll with the drills. On
      // a screen this small the button that opens them is a scroll away.
      await tester.ensureVisible(find.text(t(tester, 'common.showMore')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'common.showMore')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: '$code: playlist with its notes opened');
      expectOnScreen(tester, find.text(t(tester, 'import.addPlaylist')),
          '$code: Add to my playlists (notes)');
      expectOnScreen(tester, find.text(t(tester, 'common.cancel')),
          '$code: Cancel (notes)');
      await tester.tap(find.text(t(tester, 'common.cancel')));
      await tester.pumpAndSettle();

      // Already there, no room for more, not a drill, a newer app's.
      for (final code_ in [
        DrillCode.encodeDrill(SharedDrill(name: _longName, config: _par))!,
        '1.S.I.Cut_of',
        '3.S.I.Later',
      ]) {
        inbox.receiveCode(code_);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$code: $code_');
        expectOnScreen(
            tester, find.text(t(tester, 'common.ok')), '$code: OK ($code_)');
        await tester.tap(find.text(t(tester, 'common.ok')));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('$code: the share sheet and the import dialog fit',
        (tester) async {
      await pump(tester, code);

      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'share.action')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: share sheet');
      expect(find.text(t(tester, 'share.drillTitle')), findsOneWidget);
      // The sheet scrolls where it has to; its last button can be reached.
      await tester.ensureVisible(find.text(t(tester, 'share.copyLink')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'share.copyLink')));
      await tester.pumpAndSettle();
      expect(find.text(t(tester, 'share.copied')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: copied');
      Navigator.of(tester.element(find.text(t(tester, 'share.copied')))).pop();
      await tester.pumpAndSettle();

      // A playlist with notes as long as they get (issue #108): its page,
      // the page they are written on, and its share sheet.
      await tester.tap(find.text(t(tester, 'playlists.title')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_longName));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: playlist page');
      expect(find.text(_longNotes), findsOneWidget);
      await tester.tap(find.text(t(tester, 'common.showMore')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: notes opened');
      expect(find.text(t(tester, 'common.showLess')), findsOneWidget);

      await tester.tap(find.text(t(tester, 'common.edit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: notes page');
      expectOnScreen(
          tester, find.text(t(tester, 'common.save')), '$code: Save');
      expect(find.text('500/500'), findsOneWidget);
      // Changed, then closed: the question and its two answers fit.
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: discard');
      expectOnScreen(tester, find.text(t(tester, 'common.keepEditing')),
          '$code: Keep editing');
      expectOnScreen(
          tester, find.text(t(tester, 'common.discard')), '$code: Discard');
      await tester.tap(find.text(t(tester, 'common.discard')));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'share.action')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: '$code: share sheet with notes');
      expect(find.text(t(tester, 'share.playlistTitle')), findsOneWidget);
      expect(find.text(t(tester, 'share.noteWithNotes')), findsOneWidget);
      await tester.ensureVisible(find.text(t(tester, 'share.copyLink')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$code: its buttons');
      Navigator.of(tester.element(find.text(t(tester, 'share.copyLink'))))
          .pop();
      await tester.pumpAndSettle();
      // By its type: the button's tooltip is in the language under test.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(tester, 'nav.drills')).last);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.add_link));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        DrillLink.forCode('1.S.I.Not_a_drill_code_at_all.0000'),
      );
      await tester.pumpAndSettle();
      expect(find.text(t(tester, 'import.invalidInline')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: import dialog');
      await tester.enterText(find.byType(TextField), '7.A');
      await tester.pumpAndSettle();
      expect(find.text(t(tester, 'import.newerInline')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: newer code');
    });
  }
}
