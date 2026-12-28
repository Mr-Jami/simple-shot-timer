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
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/playlist_session.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';
import 'package:simple_shot_timer/screens/home_screen.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/big_time_display.dart';
import 'package:simple_shot_timer/widgets/mic_level_meter.dart';
import 'package:simple_shot_timer/widgets/pill_button.dart';
import 'package:simple_shot_timer/widgets/playlist_bar.dart';
import 'package:simple_shot_timer/widgets/round_action_button.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// The Timer tab while a playlist plays (issue #89): the bar, the two
/// buttons and the break, driven through the real timer with fakes behind
/// its ports.

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

/// Two par drills with an instant start; their last beep comes after 2 s.
DrillConfig _par(int sensitivity) => DrillConfig.fromSettings(AppSettings(
      delayMode: DelayMode.instant,
      drillMode: DrillMode.par,
      parDurationMs: 2000,
      sensitivityPercent: sensitivity,
    ));

const _lastBeep = Duration(seconds: 2);
const _tail = Duration(milliseconds: TimerNotifier.endTailMs);

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// Pumps the Timer tab with the playlist "Routine" (Bill Drill, then El
  /// Presidente) playing, on a [size] dp screen in the language [code].
  Future<TimerHarness> pumpPlaying(
    WidgetTester tester, {
    required bool autoPlay,
    String code = 'en',
    Size size = const Size(360, 780),
    FakeViewPadding insets = FakeViewPadding.zero,
    bool shell = false,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.saveDrills([
      CustomDrill(id: 1, name: 'Bill Drill', config: _par(20)),
      CustomDrill(id: 2, name: 'El Presidente', config: _par(30)),
    ]);
    final playlist = DrillPlaylist(
      id: 1,
      name: 'Routine',
      drillIds: const [1, 2],
      autoPlay: autoPlay,
    );
    await service.savePlaylists([playlist]);
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
    ]);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light, highContrast: false),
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
        home: shell
            ? const MainShell()
            : const Scaffold(
                body: HomeScreen(),
                // The room the tab bar takes in the app.
                bottomNavigationBar: SafeArea(child: SizedBox(height: 72)),
              ),
      ),
    ));
    expect(h.container.read(playlistPlayerProvider.notifier).play(playlist),
        isTrue);
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Routine').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return h;
  }

  /// Taps a button and lets the run it starts or stops settle.
  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  // The repeat button carries no word, only its icon and a tooltip.
  final again = find.byTooltip('Run this drill again');
  final stopBreak = find.widgetWithText(RoundActionButton, 'STOP');

  testWidgets('without auto-play: STOP, then NEXT or the repeat button',
      (tester) async {
    final h = await pumpPlaying(tester, autoPlay: false);

    expect(find.text('Routine'), findsOneWidget);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
    // The chips name the playlist's drill.
    expect(find.text('Bill Drill'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(again, findsNothing);

    await tap(tester, find.text('START'));
    expect(h.phase, TimerPhase.running);
    expect(find.text('STOP'), findsOneWidget);
    expect(again, findsNothing);

    // The last beep passes; the drill runs on until STOP.
    await tester.pump(_lastBeep + _tail + const Duration(seconds: 5));
    expect(h.phase, TimerPhase.running);

    await tap(tester, find.text('STOP'));
    expect(find.text('NEXT'), findsOneWidget);
    expect(again, findsOneWidget);
    expect(find.descendant(of: again, matching: find.byIcon(Icons.replay)),
        findsOneWidget);
    expect(
        find.descendant(of: again, matching: find.byType(Text)), findsNothing);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);

    await tap(tester, again);
    expect(h.phase, TimerPhase.running);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
    await tap(tester, find.text('STOP'));

    await tap(tester, find.text('NEXT'));
    expect(h.phase, TimerPhase.running);
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);

    // After the last drill the playlist can be run from the top.
    await tap(tester, find.text('STOP'));
    expect(find.text('START\nOVER'), findsOneWidget);
    expect(again, findsOneWidget);
    await tap(tester, find.text('START\nOVER'));
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
    expect(h.phase, TimerPhase.running);

    // The bar's button is inert while a string runs.
    await tester.tap(find.byTooltip('End playlist'));
    await tester.pump();
    expect(find.text('Routine'), findsOneWidget);
    await tap(tester, find.text('STOP'));
    await tester.tap(find.byTooltip('End playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Routine'), findsNothing);
    expect(find.text('START'), findsOneWidget);
    expect(again, findsNothing);
  });

  testWidgets(
      'with auto-play: the break counts down to the next drill, and '
      'STOP holds it', (tester) async {
    final h = await pumpPlaying(tester, autoPlay: true);

    await tap(tester, find.text('START'));
    await tester.pump(_lastBeep + _tail);
    await tester.pumpAndSettle();
    expect(h.phase, TimerPhase.finished);
    expect(find.text('BREAK'), findsOneWidget);
    expect(find.text('0:10'), findsOneWidget);
    expect(find.text('Next: El Presidente'), findsOneWidget);
    expect(find.text('NEXT'), findsOneWidget);
    expect(stopBreak, findsOneWidget);
    expect(again, findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('0:07'), findsOneWidget);

    // STOP: the break is off, the result is back, and nothing starts.
    await tap(tester, stopBreak);
    await tester.pumpAndSettle();
    expect(find.text('BREAK'), findsNothing);
    expect(find.text('NEXT'), findsOneWidget);
    expect(again, findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    expect(h.phase, TimerPhase.finished);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);

    // NEXT goes on, and the last drill ends by itself too.
    await tap(tester, find.text('NEXT'));
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);
    await tester.pump(_lastBeep + _tail);
    await tester.pumpAndSettle();
    expect(h.phase, TimerPhase.finished);
    expect(find.text('BREAK'), findsNothing);
    expect(find.text('START\nOVER'), findsOneWidget);
  });

  testWidgets('with auto-play: the next drill starts when the break is over',
      (tester) async {
    final h = await pumpPlaying(tester, autoPlay: true);
    await tap(tester, find.text('START'));
    await tester.pump(_lastBeep + _tail);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.phase, TimerPhase.running);
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);
    expect(find.text('STOP'), findsOneWidget);
    await tap(tester, find.text('STOP'));
  });

  testWidgets(
      'a next drill that cannot start: the tab says so and waits with START',
      (tester) async {
    final h = await pumpPlaying(tester, autoPlay: true);
    await tap(tester, find.text('START'));
    await tester.pump(_lastBeep + _tail);
    await tester.pumpAndSettle();
    expect(find.text('BREAK'), findsOneWidget);

    // The mic will not come on when the break is over.
    h.source.failStart = true;
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.phase, TimerPhase.idle);
    expect(
      find.text('Could not start the microphone. '
          'Close other apps that use it and try again.'),
      findsOneWidget,
    );
    expect(find.text('BREAK'), findsNothing);
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(h.env.foreground, isFalse);
    expect(h.env.awake, isFalse);

    // It still says so when the shooter is back at the phone. START runs
    // the drill the playlist waits at.
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not start'), findsOneWidget);
    h.source.failStart = false;
    await tap(tester, find.text('START'));
    expect(h.phase, TimerPhase.running);
    expect(find.textContaining('Could not start'), findsNothing);
    await tap(tester, find.text('STOP'));
  });

  testWidgets(
      'while the next drill is being started, the playlist cannot be ended',
      (tester) async {
    final h = await pumpPlaying(tester, autoPlay: true);
    await tap(tester, find.text('START'));
    await tester.pump(_lastBeep + _tail);
    // The start takes its time, so for a moment after the break the
    // timer shows no string yet.
    h.source.permissionDelay = const Duration(milliseconds: 300);
    bool launching() => h.container.read(playlistPlayerProvider)!.launching;
    for (var i = 0; !launching() && i < 300; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(launching(), isTrue);
    expect(h.phase, TimerPhase.finished);

    await tester.tap(find.byTooltip('End playlist'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Routine'), findsOneWidget);
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);
    expect(h.phase, TimerPhase.running);
    await tap(tester, find.text('STOP'));
  });

  testWidgets(
      'the tab bar holds still through the break and while the next drill '
      'is being started', (tester) async {
    final h = await pumpPlaying(tester, autoPlay: true, shell: true);
    final bar = find.byType(AppNavigationBar);
    bool inert() => tester
        .widget<AbsorbPointer>(
            find.ancestor(of: bar, matching: find.byType(AbsorbPointer)).first)
        .absorbing;
    int tab() => tester.widget<AppNavigationBar>(bar).selectedIndex;
    expect(inert(), isFalse);

    await tap(tester, find.text('START'));
    expect(inert(), isTrue);
    await tester.pump(_lastBeep + _tail);
    await tester.pump();
    expect(h.container.read(playlistPlayerProvider)!.onBreak, isTrue);
    expect(inert(), isTrue);

    h.source.permissionDelay = const Duration(milliseconds: 300);
    bool launching() => h.container.read(playlistPlayerProvider)!.launching;
    for (var i = 0; !launching() && i < 300; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(launching(), isTrue);
    expect(h.phase, TimerPhase.finished);
    expect(inert(), isTrue);

    // A tab tap now would reset the timer under the drill that is starting.
    await tester.tap(find.text('Drills'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tab(), 0);
    expect(h.phase, TimerPhase.running);
    expect(h.env.foreground, isTrue);
    expect(inert(), isTrue);

    await tap(tester, find.text('STOP'));
    await tester.pumpAndSettle();
    expect(inert(), isFalse);
  });

  testWidgets('a tap on a mark goes to its drill, which waits for START',
      (tester) async {
    // Issue #160.
    final h = await pumpPlaying(tester, autoPlay: true);
    PlaylistSession session() => h.container.read(playlistPlayerProvider)!;
    final first = find.byTooltip('Drill 1 of 2 · Bill Drill');
    final second = find.byTooltip('Drill 2 of 2 · El Presidente');
    final bar = tester.getRect(find.byType(PlaylistBar));

    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(find.text('Drill 2 of 2 · El Presidente'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(h.phase, TimerPhase.idle, reason: 'nothing starts by itself');

    // Not while a string runs.
    await tap(tester, find.text('START'));
    expect(h.phase, TimerPhase.running);
    await tap(tester, first);
    expect(session().index, 1);
    expect(h.phase, TimerPhase.running);
    h.source.fire(700);
    await tap(tester, find.text('STOP'));
    await tester.pumpAndSettle();
    expect(find.text('TOTAL'), findsOneWidget);

    // Back, from the result: that is over then.
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('TOTAL'), findsNothing);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(h.store.strings, hasLength(1), reason: 'saved as it was');
    expect(session().ran, {1});
    expect(tester.getRect(find.byType(PlaylistBar)), bar);
  });

  testWidgets('the marks can be hit, and never end the playlist',
      (tester) async {
    final chosen = <int>[];
    var ended = 0;
    final drills = [
      for (var i = 1; i <= DrillPlaylist.maxDrills; i++)
        CustomDrill(id: i, name: 'Drill no. $i', config: _par(20)),
    ];
    for (final count in [2, 5, DrillPlaylist.maxDrills]) {
      chosen.clear();
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: buildAppTheme(Brightness.light, highContrast: false),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 328,
              child: PlaylistBar(
                session: PlaylistSession(
                  playId: 1,
                  playlistId: 1,
                  name: 'Routine',
                  steps: drills.take(count).toList(),
                  autoPlay: false,
                  breakSeconds: 0,
                ),
                onGoTo: chosen.add,
                onEnd: () => ended++,
              ),
            ),
          ),
        ),
      ));
      for (var i = 0; find.text('Routine').evaluate().isEmpty && i < 200; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      final bar = tester.getRect(find.byType(PlaylistBar));
      expect(bar.height, closeTo(74, 2), reason: 'no room taken from the time');
      for (var i = 0; i < count; i++) {
        final mark = tester.getRect(
            find.byTooltip('Drill ${i + 1} of $count · Drill no. ${i + 1}'));
        expect(mark.height, 36);
        // From its top to the edge of the bar.
        for (final y in [mark.top + 1, mark.center.dy, bar.bottom - 3]) {
          await tester.tapAt(Offset(mark.center.dx, y));
        }
      }
      await tester.pump();
      expect(chosen, [
        for (var i = 0; i < count; i++) ...[i, i, i],
      ]);
      expect(ended, 0);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader hears each mark as a button with its drill',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await pumpPlaying(tester, autoPlay: false);
    final mark = find.semantics.byPredicate((node) =>
        node.getSemanticsData().flagsCollection.isButton &&
        node.label == 'Drill 2 of 2 · El Presidente');
    expect(mark, findsOne);
    tester.semantics.tap(mark);
    await tester.pumpAndSettle();
    expect(h.container.read(playlistPlayerProvider)!.index, 1);
    semantics.dispose();
  });

  testWidgets('back on the tab after a drill, the idle view names the next one',
      (tester) async {
    final h = await pumpPlaying(tester, autoPlay: false);
    await tap(tester, find.text('START'));
    await tap(tester, find.text('STOP'));

    // What deleting its string does to a finished result.
    h.timer.resetIfFinished();
    await tester.pumpAndSettle();
    expect(find.text('Next: El Presidente'), findsOneWidget);
    expect(find.text('NEXT'), findsOneWidget);
    expect(again, findsOneWidget);
    expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
  });

  group('everything keeps to its place on a small phone', () {
    for (final locale in kSupportedAppLocales) {
      testWidgets('in ${locale.code}', (tester) async {
        // 360 x 640 dp with a status bar and a three-button bar, the
        // smallest screen the app is checked on.
        final h = await pumpPlaying(
          tester,
          autoPlay: true,
          code: locale.code,
          size: const Size(360, 640),
          insets: const FakeViewPadding(top: 84, bottom: 144),
        );
        Rect rect(Finder finder) => tester.getRect(finder);
        final bar = find.byType(PlaylistBar);
        final number = find.byType(BigTimeDisplay);
        // Below the bar, above whatever follows, with half a pixel to spare
        // for rounding.
        void between(Finder what, Finder above, Finder below) {
          expect(
              rect(what).top, greaterThanOrEqualTo(rect(above).bottom - 0.5));
          expect(rect(what).bottom, lessThanOrEqualTo(rect(below).top + 0.5));
        }

        // Idle, before the first drill.
        between(find.byIcon(Icons.timer_outlined), bar, find.byType(Wrap));
        between(find.byType(Wrap), bar, find.byType(PillButton));

        // Running: the number between the bar and the stats.
        await tap(tester, find.byIcon(Icons.play_arrow));
        expect(h.phase, TimerPhase.running);
        between(number, bar, find.byType(MicLevelMeter));
        // At its full size, not shrunk to fit.
        expect(rect(number).height, greaterThan(110));
        h.source.fire(600);
        h.source.fire(900);

        // The break: the countdown between the last result and what is next.
        await tester.pump(_lastBeep + _tail);
        await tester.pumpAndSettle();
        expect(h.container.read(playlistPlayerProvider)!.onBreak, isTrue);
        between(number, bar, find.textContaining('El Presidente'));
        between(find.byType(Wrap), number, find.byType(PillButton));

        // Stopped: the result with both buttons under it.
        await tap(tester, find.byIcon(Icons.stop));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.replay), findsOneWidget);
        between(number, bar, find.byIcon(Icons.list_alt));
        between(find.byIcon(Icons.list_alt), bar, find.byType(PillButton));

        // Its string deleted: idle again, naming the next drill.
        h.timer.resetIfFinished();
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.skip_next), findsOneWidget);
        between(find.byIcon(Icons.timer_outlined), bar, find.byType(Wrap));
        between(find.byType(Wrap), bar, find.byType(PillButton));
      });
    }
  });
}
