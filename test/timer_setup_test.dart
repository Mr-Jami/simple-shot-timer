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
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_inbox_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/big_time_display.dart';
import 'package:simple_shot_timer/widgets/drill_controls.dart';
import 'package:simple_shot_timer/widgets/setup_chips.dart';

import 'drill_controls_driver.dart';
import 'roboto.dart';
import 'timer_harness.dart';

/// Timer setup on the Timer tab (issue #115): the chips that open it, before
/// a string and after it, the ones that don't, and the ways between the tabs.

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

/// A par drill with an instant start: it runs as soon as START is tapped.
const _par = AppSettings(
  delayMode: DelayMode.instant,
  drillMode: DrillMode.par,
  parDurationMs: 2000,
);

/// Every chip at its longest, and every control a drill can have at once.
const _busy = AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.random,
  parDurationMs: 12500,
  parRepeatCount: 12,
  parIntervalMs: 4000,
);

/// As long as a name gets, in wide letters.
const _longName = 'WWWWWWWWWW MMMMMMMMMM WWWWWWWWWW MMMMMMM';

const _routine = DrillPlaylist(id: 1, name: 'Routine', drillIds: [1, 2]);

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// Pumps the app's tabs over [settings], which are those of the saved
  /// drill [name], on a [size] dp screen.
  Future<TimerHarness> pumpApp(
    WidgetTester tester, {
    AppSettings settings = _par,
    String name = 'Bill Drill',
    String code = 'en',
    Size size = const Size(360, 780),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    // The status bar, and the bar with the three buttons.
    const bars = FakeViewPadding(top: 24 * 3, bottom: 48 * 3);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.save(settings);
    await service.saveDrills([
      CustomDrill(
          id: 1, name: name, config: DrillConfig.fromSettings(settings)),
      CustomDrill(
        id: 2,
        name: 'El Presidente',
        config: DrillConfig.fromSettings(
          settings.copyWith(parDurationMs: 9000),
        ),
      ),
    ]);
    await service.savePlaylists([_routine]);
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
    ]);
    var loaded = false;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light, highContrast: false),
        locale: Locale(code),
        supportedLocales: [for (final l in kSupportedAppLocales) l.locale],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(builder: (context) {
          loaded = context.dateLocale == code;
          return const MainShell();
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
    return h;
  }

  final sheet = find.byType(DrillControls);
  final chips = find.byType(SetupChips);
  Finder setupChip(String label) =>
      find.descendant(of: chips, matching: find.text(label));

  /// The chip of [label] as a button, if it is one.
  Finder chipButton(String label) =>
      find.ancestor(of: setupChip(label), matching: find.byType(TextButton));

  AppSettings settings(TimerHarness h) => h.container.read(settingsProvider);
  int tab(WidgetTester tester) => tester
      .widget<AppNavigationBar>(find.byType(AppNavigationBar))
      .selectedIndex;

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// Taps START or STOP and lets the run it starts or stops settle.
  Future<void> press(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// A run up to its result: with a shot at five seconds, or with none.
  Future<void> run(
    WidgetTester tester,
    TimerHarness h, {
    bool shot = true,
  }) async {
    await press(tester, 'START');
    if (shot) h.source.fire(5000);
    await tester.pump(const Duration(milliseconds: 50));
    await press(tester, 'STOP');
    await tester.pumpAndSettle();
    expect(h.phase, TimerPhase.finished);
  }

  Future<void> play(WidgetTester tester, TimerHarness h) async {
    expect(h.container.read(playlistPlayerProvider.notifier).play(_routine),
        isTrue);
    await tester.pumpAndSettle();
  }

  group('on Ready', () {
    testWidgets('each chip but the name opens the sheet', (tester) async {
      await pumpApp(tester);
      for (final label in ['Par mode', 'Instant start', 'Par 2.0s']) {
        expect(sheet, findsNothing);
        await tap(tester, setupChip(label));
        expect(sheet, findsOneWidget, reason: label);
        expect(find.text('Timer setup'), findsOneWidget);
        await tap(tester, find.text('Done'));
      }
      expect(sheet, findsNothing);
      expect(tab(tester), 0);
    });

    testWidgets('Back, a tap outside and a swipe down close it too',
        (tester) async {
      await pumpApp(tester);
      Future<void> open() async {
        await tap(tester, setupChip('Par mode'));
        expect(sheet, findsOneWidget);
      }

      await open();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);

      await open();
      await tester.tapAt(const Offset(180, 40));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);

      await open();
      await tester.fling(find.text('Timer setup'), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tab(tester), 0);

      // Not only by its title (issue #160).
      await open();
      await tester.fling(find.text('START DELAY'), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets('a change is stored at once, and the chips follow',
        (tester) async {
      final h = await pumpApp(tester);
      expect(setupChip('Bill Drill'), findsOneWidget);
      await tap(tester, setupChip('Par 2.0s'));

      await slide(tester, 'Duration', 5000);
      // Behind the sheet, which is still open.
      expect(sheet, findsOneWidget);
      expect(setupChip('Par 5.0s'), findsOneWidget);
      expect(settings(h).parDurationMs, 5000);
      // The settings are no longer those of the saved drill.
      expect(setupChip('Bill Drill'), findsNothing);

      await pick(tester, 'Stage');
      expect(setupChip('Stage mode'), findsOneWidget);
      expect(setupChip('Stage 60s'), findsOneWidget);
      expect(setupChip('Par 5.0s'), findsNothing);
    });

    testWidgets('another mode does not move the choices', (tester) async {
      await pumpApp(tester, settings: const AppSettings());
      await tap(tester, setupChip('Standard mode'));
      final place = tester.getRect(chip('Par'));
      await pick(tester, 'Par');
      expect(tester.getRect(chip('Par')).top, place.top);
      await pick(tester, 'Instant');
      expect(tester.getRect(chip('Par')).top, place.top);
    });

    testWidgets('two taps at once open one sheet', (tester) async {
      await pumpApp(tester);
      await tester.tap(setupChip('Par mode'));
      await tester.tap(setupChip('Par 2.0s'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      await tap(tester, find.text('Done'));
      expect(sheet, findsNothing);
    });

    testWidgets('a chip is a button of 48 dp that says what it opens',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      for (final (label, hint) in [
        ('Bill Drill', 'Opens your saved drills'),
        ('Par mode', 'Opens timer setup'),
        ('Instant start', 'Opens timer setup'),
        ('Par 2.0s', 'Opens timer setup'),
      ]) {
        final size = tester.getSize(chipButton(label));
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        // One node: what it says, what it is and what a tap does.
        expect(
          tester.getSemantics(setupChip(label)),
          isSemantics(
            label: label,
            hint: hint,
            isButton: true,
            isEnabled: true,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      // To a finger it is that large as well: just above the visible chip.
      final visible = tester.getRect(setupChip('Par 2.0s'));
      await tester.tapAt(visible.topCenter - const Offset(0, 12));
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      handle.dispose();
    });
  });

  group('on the result', () {
    final total = find.descendant(
      of: find.byType(BigTimeDisplay),
      matching: find.text('5.00'),
    );

    testWidgets('a new par time leaves the result, and the next START has it',
        (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h);
      expect(total, findsOneWidget);
      expect(find.text('Review'), findsOneWidget);

      await tap(tester, setupChip('Par 2.0s'));
      expect(sheet, findsOneWidget);
      await slide(tester, 'Duration', 7000);
      await tap(tester, find.text('Done'));
      expect(h.phase, TimerPhase.finished);
      expect(total, findsOneWidget);
      expect(setupChip('Par 7.0s'), findsOneWidget);

      await run(tester, h);
      expect(
        [for (final s in h.store.strings) s.pars.single.durationMs],
        [2000, 7000],
      );
    });

    testWidgets('they stand on top, where the countdown has them',
        (tester) async {
      final h = await pumpApp(
        tester,
        settings: _par.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 2000),
      );
      await press(tester, 'START');
      expect(h.phase, TimerPhase.countdown);
      final before = tester.getRect(setupChip('Par mode'));
      await tester.pump(const Duration(seconds: 2));
      expect(h.phase, TimerPhase.running);
      h.source.fire(5000);
      await tester.pump(const Duration(milliseconds: 50));
      await press(tester, 'STOP');
      await tester.pumpAndSettle();
      final after = tester.getRect(setupChip('Par mode'));
      expect(after.top, moreOrLessEquals(before.top, epsilon: 6));
      expect(after.bottom,
          lessThan(tester.getRect(find.byType(BigTimeDisplay)).top));
    });

    testWidgets('a shot added later goes into the string as it was run',
        (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h, shot: false);
      expect(find.text('No shots detected'), findsOneWidget);

      // Dry fire ends here every time, and the par time changes here.
      await tap(tester, setupChip('Par 2.0s'));
      await slide(tester, 'Duration', 7000);
      await pick(tester, 'Stage');
      await tap(tester, find.text('Done'));
      expect(find.text('No shots detected'), findsOneWidget);
      expect(setupChip('Stage mode'), findsOneWidget);

      await h.timer.addShotAfterRun(1500);
      await tester.pumpAndSettle();
      final saved = h.store.strings.single;
      expect(saved.drillMode, DrillMode.par);
      expect(saved.pars.single.durationMs, 2000);
    });

    testWidgets('the name leads to the drill, and the result waits',
        (tester) async {
      final h = await pumpApp(tester);
      await run(tester, h);
      await tap(tester, setupChip('Bill Drill'));
      expect(tab(tester), 1);
      expect(h.phase, TimerPhase.finished);
      await tap(tester, find.text('Timer'));
      expect(find.text('TOTAL'), findsOneWidget);
    });
  });

  group('nothing opens', () {
    testWidgets('during the countdown and the run', (tester) async {
      final h = await pumpApp(
        tester,
        settings: _par.copyWith(delayMode: DelayMode.fixed, fixedDelayMs: 5000),
      );
      expect(chipButton('Par mode'), findsOneWidget);
      final places = [
        for (final label in ['Bill Drill', 'Par mode', 'Par 2.0s'])
          tester.getCenter(setupChip(label)),
      ];

      // Ready is on its way out, and its chips are still there to be hit.
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 20));
      expect(h.phase, TimerPhase.countdown);
      for (final place in places) {
        await tester.tapAt(place);
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(sheet, findsNothing);
      expect(tab(tester), 0);

      await tester.pump(const Duration(milliseconds: 500));
      expect(h.phase, TimerPhase.countdown);
      for (final label in ['Bill Drill', 'Par mode', 'Par 2.0s']) {
        expect(setupChip(label), findsOneWidget);
        expect(chipButton(label), findsNothing);
        await tester.tap(setupChip(label), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(sheet, findsNothing);
      expect(tab(tester), 0);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
      expect(h.phase, TimerPhase.running);
      expect(chips, findsNothing);
      await press(tester, 'STOP');
    });

    testWidgets('over a run that START has just asked for', (tester) async {
      final h = await pumpApp(tester);
      h.source.permissionDelay = const Duration(milliseconds: 300);
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 20));
      expect(h.phase, TimerPhase.idle);
      await tester.tap(setupChip('Par 2.0s'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(sheet, findsNothing);

      // The drill's name leads to another tab, and so does the bar: the run
      // would be out of reach there, with the bar locked (issue #160).
      await tester.tap(setupChip('Bill Drill'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('History'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 20));
      expect(h.phase, TimerPhase.idle);
      expect(tab(tester), 0);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 500));
      expect(h.phase, TimerPhase.running);
      expect(tab(tester), 0);
      await press(tester, 'STOP');
      expect(h.phase, TimerPhase.finished);
    });

    testWidgets('nor does the first START run on a tab that was left',
        (tester) async {
      // Until the microphone was asked for, START first looks up whether it
      // is allowed. A tab tapped meanwhile is on screen by then.
      final h = await pumpApp(tester);
      h.micAccess.lookupTakes = const Duration(milliseconds: 200);
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('History'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tab(tester), isNot(0));
      expect(h.phase, TimerPhase.idle);

      await tap(tester, find.text('Timer'));
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 300));
      expect(h.phase, TimerPhase.running);
      await press(tester, 'STOP');
    });

    testWidgets('and START does not run under a sheet a tap has just opened',
        (tester) async {
      final h = await pumpApp(tester);
      final start = tester.getCenter(find.text('START'));
      await tester.tap(setupChip('Par 2.0s'));
      await tester.tapAt(start);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(h.phase, TimerPhase.idle);
      await tap(tester, find.text('Done'));
      await press(tester, 'START');
      expect(h.phase, TimerPhase.running);
      await press(tester, 'STOP');
    });

    testWidgets('while a playlist is playing', (tester) async {
      final h = await pumpApp(tester);
      await play(tester, h);
      for (final label in ['Bill Drill', 'Par mode', 'Par 2.0s']) {
        expect(setupChip(label), findsOneWidget);
        expect(chipButton(label), findsNothing);
        await tester.tap(setupChip(label), warnIfMissed: false);
        await tester.pumpAndSettle();
      }
      expect(sheet, findsNothing);
      expect(tab(tester), 0);

      // A result has no chips there: they would be the next drill's.
      await run(tester, h);
      expect(find.text('NEXT'), findsOneWidget);
      expect(chips, findsNothing);

      // Ready tells the next drill, and only tells.
      h.timer.resetIfFinished();
      await tester.pumpAndSettle();
      expect(setupChip('Par 9.0s'), findsOneWidget);
      expect(chipButton('Par 9.0s'), findsNothing);
      expect(h.container.read(playlistPlayerProvider), isNotNull);

      // Without the playlist they are buttons again.
      await tap(tester, find.byTooltip('End playlist'));
      expect(chipButton('Par 2.0s'), findsOneWidget);
    });
  });

  testWidgets('the break tells the next drill, and only tells', (tester) async {
    final h = await pumpApp(tester);
    await h.container
        .read(drillPlaylistsProvider.notifier)
        .setAutoPlay(_routine.id, true);
    await play(tester, h);
    await press(tester, 'START');
    // Its one par beep, and the drill ends by itself.
    await tester
        .pump(const Duration(milliseconds: 2000 + TimerNotifier.endTailMs));
    await tester.pumpAndSettle();
    expect(find.text('BREAK'), findsOneWidget);
    expect(setupChip('Par 9.0s'), findsOneWidget);
    expect(chipButton('Par 9.0s'), findsNothing);
    await tester.tap(setupChip('Par 9.0s'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(sheet, findsNothing);
    // Stopped, the result is back, and it has none.
    await tester.tap(find.text('STOP'));
    await tester.pumpAndSettle();
    expect(find.text('NEXT'), findsOneWidget);
    expect(chips, findsNothing);
  });

  testWidgets('a shared drill saved over the sheet leaves the tab under it',
      (tester) async {
    final h = await pumpApp(tester);
    await tap(tester, setupChip('Par mode'));
    h.container.read(drillInboxProvider.notifier).receiveCode(
          DrillCode.encodeDrill(SharedDrill(
            name: 'Shared one',
            config: DrillConfig.fromSettings(_busy),
          ))!,
        );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Add to my drills'));
    expect(h.container.read(customDrillsProvider), hasLength(3));
    expect(sheet, findsOneWidget);
    await tap(tester, find.text('Done'));
    expect(tab(tester), 0);
  });

  testWidgets('the name opens the saved drills, whichever side was showing',
      (tester) async {
    final h = await pumpApp(tester);
    h.container.read(drillsSectionProvider.notifier).state =
        DrillsSection.playlists;
    await tap(tester, setupChip('Bill Drill'));
    expect(tab(tester), 1);
    final checked = find.ancestor(
      of: find.byIcon(Icons.check_circle),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: checked, matching: find.text('Bill Drill')),
      findsOneWidget,
    );
    expect(sheet, findsNothing);
  });

  group('the row in Settings', () {
    final row = find.widgetWithText(ListTile, 'Timer setup');

    testWidgets('tells the values, goes to the Timer tab and opens the sheet',
        (tester) async {
      final h = await pumpApp(tester);
      await tap(tester, find.text('Settings'));
      expect(tab(tester), 4);
      expect(
        find.descendant(
          of: row,
          matching: find.text('Par mode · Instant start · Par 2.0s'),
        ),
        findsOneWidget,
      );
      // The controls themselves are gone from the tab.
      expect(sheet, findsNothing);

      await tap(tester, row);
      expect(tab(tester), 0);
      expect(sheet, findsOneWidget);
      await slide(tester, 'Duration', 3000);
      await tap(tester, find.text('Done'));
      expect(find.text('Ready'), findsOneWidget);
      expect(setupChip('Par 3.0s'), findsOneWidget);
      expect(settings(h).parDurationMs, 3000);
    });

    testWidgets('says why it is greyed out while a playlist is playing',
        (tester) async {
      final h = await pumpApp(tester);
      await play(tester, h);
      await tap(tester, find.text('Settings'));
      final settingsTab = tab(tester);
      expect(
        find.descendant(of: row, matching: find.text('A playlist is playing')),
        findsOneWidget,
      );
      expect(tester.widget<ListTile>(row).enabled, isFalse);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tab(tester), settingsTab);
      expect(sheet, findsNothing);
      expect(h.container.read(playlistPlayerProvider), isNotNull);

      h.container.read(playlistPlayerProvider.notifier).end();
      await tester.pumpAndSettle();
      await tap(tester, row);
      expect(tab(tester), 0);
      expect(sheet, findsOneWidget);
    });
  });

  group('on a small phone', () {
    testWidgets(
        'a result has its chips, and one row of them costs the time nothing',
        (tester) async {
      final h = await pumpApp(tester, size: const Size(360, 640));
      // How large the time is on the screen, of the size it asks for.
      double share() {
        final time = find.byType(BigTimeDisplay);
        return tester.getRect(time).height / tester.getSize(time).height;
      }

      // With a drill's name the chips need a second row, and the time gives
      // up some of its size for it.
      await run(tester, h);
      expect(chipButton('Bill Drill'), findsOneWidget);
      expect(chipButton('Par 2.0s'), findsOneWidget);
      expect(share(), greaterThan(0.7));

      await tap(tester, setupChip('Par 2.0s'));
      await slide(tester, 'Duration', 7000);
      await tap(tester, find.text('Done'));
      expect(chipButton('Par 7.0s'), findsOneWidget);
      expect(share(), 1);
    });

    /// Walks Ready, the sheet, the result and the Settings row.
    Future<void> walk(
      WidgetTester tester,
      String code,
      double textScale, {
      required void Function(TimerHarness h) onResult,
    }) async {
      final h = await pumpApp(
        tester,
        settings: _busy,
        name: _longName,
        code: code,
        size: const Size(360, 640),
        textScale: textScale,
      );
      final app = tester.element(find.byType(MainShell));
      // Not by the word alone: in some languages Ready is the same one.
      final done = find.widgetWithText(TextButton, app.tr('common.done'));
      final width = tester.getSize(find.byType(MainShell)).width;
      void expectInside(Finder what, String name) {
        final box = tester.getRect(what);
        expect(box.left >= 0 && box.right <= width, isTrue,
            reason: '$code: $name at $box');
      }

      expect(tester.takeException(), isNull, reason: '$code: Ready');
      expectInside(chips, 'chips on Ready');

      await tap(tester, setupChip(app.tr('home.delayRandom')));
      expect(sheet, findsOneWidget);
      expect(done.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: sheet');
      final list = tester
          .state<ScrollableState>(
              find.ancestor(of: sheet, matching: find.byType(Scrollable)).first)
          .position;
      list.jumpTo(list.maxScrollExtent);
      await tester.pumpAndSettle();
      // The last control clears the buttons of the phone.
      expect(
        tester.getRect(row(app.tr('settings.parInterval'))).bottom,
        lessThanOrEqualTo(640 - 48),
      );
      expect(tester.takeException(), isNull, reason: '$code: sheet, end');
      await tap(tester, done);

      h.container.read(settingsProvider.notifier).update(
            (s) => s.copyWith(delayMode: DelayMode.instant),
          );
      await tester.pumpAndSettle();
      h.timer.start();
      await tester.pump(const Duration(milliseconds: 50));
      h.source.fire(5000);
      await tester.pump(const Duration(milliseconds: 50));
      h.timer.stop();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(h.phase, TimerPhase.finished);
      expect(tester.takeException(), isNull, reason: '$code: result');
      onResult(h);

      await tap(tester, find.text(app.tr('nav.settings')));
      expect(find.text(app.tr('setup.title')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$code: Settings');
    }

    for (final locale in kSupportedAppLocales) {
      final code = locale.code;

      testWidgets('$code: with large text the time of a result is readable',
          (tester) async {
        await walk(tester, code, 1.3, onResult: (_) {
          final time = tester.getRect(find.byType(BigTimeDisplay));
          // Two thirds of its full size at least, with the chips on top or,
          // where the two buttons need two rows, without them.
          expect(time.height, greaterThan(95));
          final wraps = tester.getTopLeft(find.byIcon(Icons.add)).dy >
              tester.getBottomLeft(find.byIcon(Icons.list_alt)).dy;
          expect(chips, wraps ? findsNothing : findsOneWidget);
          if (!wraps) {
            expect(tester.getRect(chips).bottom, lessThanOrEqualTo(time.top));
          }
        });
      });

      testWidgets('$code: nothing overflows at 200 %', (tester) async {
        await walk(tester, code, 2, onResult: (_) {});
      });
    }
  });
}
