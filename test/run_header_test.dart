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
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/big_time_display.dart';
import 'package:simple_shot_timer/widgets/drill_controls.dart';
import 'package:simple_shot_timer/widgets/mic_level_meter.dart';
import 'package:simple_shot_timer/widgets/playlist_bar.dart';
import 'package:simple_shot_timer/widgets/run_header.dart';
import 'package:simple_shot_timer/widgets/setup_chips.dart';

import 'roboto.dart';
import 'timer_harness.dart';

// The Timer tab while a string runs (issue #127): first its header alone, with
// the line that fills until the beep, then the large time alone, then both in
// the app.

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

/// As long as a name gets, in wide letters.
const _longName = 'WWWWWWWWWW MMMMMMMMMM WWWWWWWWWW MMMMMMM';

const _routine = DrillPlaylist(id: 1, name: 'Routine', drillIds: [1, 2]);

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// Pumps [home] in the app's theme and the language [code].
  Future<void> pump(WidgetTester tester, Widget home,
      {String code = 'en'}) async {
    var loaded = false;
    await tester.pumpWidget(MaterialApp(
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
        return home;
      }),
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

  final header = find.byType(RunHeader);
  Finder inHeader(Finder what) => find.descendant(of: header, matching: what);
  // The line: first all of it, then on top what is filled, and the mark.
  final bars = inHeader(find.byType(DecoratedBox));
  final mark = inHeader(find.byType(ColoredBox));

  /// How much of the line is filled, 0 to 1.
  double filled(WidgetTester tester) =>
      tester.getSize(bars.last).width / tester.getSize(bars.first).width;

  group('the header', () {
    /// Shows it as wide as on a 360 dp phone.
    Future<void> show(
      WidgetTester tester,
      AppSettings settings, {
      int elapsedMs = 0,
      int cycle = 1,
      String? drillName = 'El Presidente',
      bool compact = false,
    }) =>
        pump(
          tester,
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 328,
                child: RunHeader(
                  config: DrillConfig.fromSettings(settings),
                  elapsedMs: elapsedMs,
                  cycle: cycle,
                  drillName: drillName,
                  compact: compact,
                ),
              ),
            ),
          ),
        );

    testWidgets('names the drill and its par time, above the line',
        (tester) async {
      await show(tester, _par);
      expect(find.text('El Presidente'), findsOneWidget);
      expect(tester.getBottomLeft(find.text('Par 2.0s')).dy,
          lessThan(tester.getTopLeft(bars.first).dy));
      expect(find.textContaining('CYCLE'), findsNothing);
    });

    testWidgets('the line fills until the beep, and stays full after it',
        (tester) async {
      for (final (elapsedMs, share) in [
        (0, 0.0),
        (500, 0.25),
        (1900, 0.95),
        (2000, 1.0),
        (2050, 1.0),
        (7000, 1.0),
      ]) {
        await show(tester, _par, elapsedMs: elapsedMs);
        expect(filled(tester), closeTo(share, 0.001), reason: '$elapsedMs ms');
        expect(tester.getTopLeft(bars.last), tester.getTopLeft(bars.first));
        // The beep's mark ends it, and does not move.
        final line = tester.getRect(bars.first);
        expect(tester.getRect(mark).left, line.right + 2);
        expect(tester.getRect(mark).height, greaterThan(line.height));
      }
    });

    testWidgets('a Stage drill has its stage time and the line for it',
        (tester) async {
      await show(
        tester,
        // The par repeats of the settings are not for it.
        const AppSettings(
          drillMode: DrillMode.stage,
          stageDurationMs: 60000,
          parRepeatCount: 3,
        ),
        elapsedMs: 15000,
      );
      expect(find.text('Stage 60s'), findsOneWidget);
      expect(find.textContaining('CYCLE'), findsNothing);
      expect(filled(tester), closeTo(0.25, 0.001));
    });

    testWidgets('a Standard drill has its name and no line', (tester) async {
      const standard = AppSettings();
      await show(tester, standard, elapsedMs: 3000);
      expect(inHeader(find.byType(Text)), findsOneWidget);
      expect(find.text('El Presidente'), findsOneWidget);
      expect(mark, findsNothing);

      await show(tester, standard, drillName: null);
      expect(inHeader(find.byType(Text)), findsNothing);
    });

    testWidgets('without a saved drill there is the par time alone',
        (tester) async {
      await show(tester, _par, drillName: null);
      expect(inHeader(find.byType(Text)), findsOneWidget);
      expect(find.text('Par 2.0s'), findsOneWidget);
    });

    testWidgets('a par time of zero has no beep, so no line', (tester) async {
      await show(tester, _par.copyWith(parDurationMs: 0), elapsedMs: 3000);
      expect(tester.takeException(), isNull);
      expect(mark, findsNothing);
    });

    testWidgets('several par beeps add the cycle, below the line',
        (tester) async {
      await show(
        tester,
        _par.copyWith(parRepeatCount: 4),
        elapsedMs: 500,
        cycle: 2,
      );
      expect(filled(tester), closeTo(0.25, 0.001),
          reason: 'the line is for the beep of this cycle');
      expect(find.text('Par 2.0s × 4'), findsOneWidget);
      expect(tester.getTopLeft(find.text('CYCLE 2 OF 4')).dy,
          greaterThan(tester.getBottomLeft(mark).dy));
    });

    testWidgets('on a compact screen only the drill and its time are left out',
        (tester) async {
      await show(tester, _par.copyWith(parRepeatCount: 4),
          cycle: 2, compact: true);
      expect(inHeader(find.byType(Text)), findsOneWidget);
      expect(find.text('CYCLE 2 OF 4'), findsOneWidget);
      expect(mark, findsOneWidget);
      expect(tester.getSize(header).height, lessThan(50));
    });

    testWidgets('a long name is cut, the time is not', (tester) async {
      await show(tester, _par, drillName: _longName);
      expect(tester.takeException(), isNull);
      bool cut(String text) => tester
          .renderObject<RenderParagraph>(find.text(text))
          .didExceedMaxLines;
      expect(cut(_longName), isTrue);
      expect(cut('Par 2.0s'), isFalse);
      // Both are in the middle together: no gap where the name is cut.
      final box = tester.getRect(header);
      final before = tester.getRect(find.text(_longName)).left - box.left;
      final after = box.right - tester.getRect(find.text('Par 2.0s')).right;
      expect(before, greaterThan(0));
      expect(after, moreOrLessEquals(before, epsilon: 0.5));
    });

    testWidgets('is one line to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, _par, elapsedMs: 500);
      expect(
        find.bySemanticsLabel(RegExp(r'^El Presidente\s+·\s+Par 2\.0s$')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('.')), findsOneWidget,
          reason: 'the line would only repeat it');
      semantics.dispose();
    });
  });

  group('the time', () {
    /// The digits as they are on the screen.
    Future<Size> digits(WidgetTester tester, int ms,
        {double width = 328}) async {
      await pump(
        tester,
        Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: BigTimeDisplay(timeMs: ms, label: 'TIME'),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return tester
          .getRect(find.text((ms / 1000).toStringAsFixed(2)).last)
          .size;
    }

    testWidgets('is as large as the width allows, up to 1.5 times of before',
        (tester) async {
      final phone = await digits(tester, 12340);
      expect(phone.height, greaterThan(1.35 * 96));
      expect(phone.width, inInclusiveRange(320, 328.5));
      expect((await digits(tester, 12340, width: 500)).height, 144);
    });

    testWidgets('keeps its size when it passes ten seconds', (tester) async {
      final height = (await digits(tester, 0)).height;
      for (final ms in [9990, 10000, 99990]) {
        expect((await digits(tester, ms)).height, closeTo(height, 0.5),
            reason: '$ms ms');
      }
    });

    testWidgets('fits the width past a hundred seconds, on one line',
        (tester) async {
      final size = await digits(tester, 188880);
      expect(size.width, lessThanOrEqualTo(328.5));
      expect(size.height, inInclusiveRange(96, 135));
    });

    testWidgets('is the only number a screen reader finds', (tester) async {
      final semantics = tester.ensureSemantics();
      await digits(tester, 1230);
      expect(find.bySemanticsLabel(RegExp('1.23')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('99.99')), findsNothing);
      semantics.dispose();
    });
  });

  group('a string', () {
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
        for (final id in [1, 2])
          CustomDrill(
            id: id,
            name: id == 1 ? name : 'El Presidente',
            config: DrillConfig.fromSettings(
              settings.copyWith(parDurationMs: id * settings.parDurationMs),
            ),
          ),
      ]);
      await service.savePlaylists([_routine]);
      final h = TimerHarness(prefs, overrides: [
        historyProvider.overrideWith(_NoHistory.new),
      ]);
      await pump(
        tester,
        UncontrolledProviderScope(
          container: h.container,
          child: const MainShell(),
        ),
        code: code,
      );
      return h;
    }

    final number = find.byType(BigTimeDisplay);

    /// Taps START or STOP and lets the run it starts or stops settle.
    Future<void> press(WidgetTester tester, IconData button) async {
      await tester.tap(find.byIcon(button));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('shows its drill, and nothing opens from there',
        (tester) async {
      final h = await pumpApp(tester);
      expect(header, findsNothing);
      await press(tester, Icons.play_arrow);
      expect(h.phase, TimerPhase.running);

      expect(inHeader(find.text('Bill Drill')), findsOneWidget);
      expect(inHeader(find.text('Par 2.0s')), findsOneWidget);
      expect(find.byType(SetupChips), findsNothing);
      expect(inHeader(find.byType(InkWell)), findsNothing);
      for (final text in ['Bill Drill', 'Par 2.0s']) {
        await tester.tap(inHeader(find.text(text)), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(DrillControls), findsNothing);
      expect(
        tester
            .widget<AppNavigationBar>(find.byType(AppNavigationBar))
            .selectedIndex,
        0,
      );
      expect(h.phase, TimerPhase.running);
      await press(tester, Icons.stop);
      expect(header, findsNothing);
    });

    testWidgets('of a setup changed by hand has no name', (tester) async {
      final h = await pumpApp(tester);
      h.container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(parDurationMs: 3000));
      await tester.pumpAndSettle();
      await press(tester, Icons.play_arrow);
      expect(inHeader(find.text('Bill Drill')), findsNothing);
      expect(inHeader(find.text('Par 3.0s')), findsOneWidget);
      await press(tester, Icons.stop);
    });

    testWidgets('of a playlist leaves the name to the bar', (tester) async {
      final h = await pumpApp(tester);
      h.container.read(playlistPlayerProvider.notifier).play(_routine);
      await tester.pumpAndSettle();
      await press(tester, Icons.play_arrow);
      expect(h.phase, TimerPhase.running);
      expect(find.text('Drill 1 of 2 · Bill Drill'), findsOneWidget);
      expect(inHeader(find.text('Bill Drill')), findsNothing);
      expect(inHeader(find.text('Par 2.0s')), findsOneWidget);
      await press(tester, Icons.stop);
    });

    testWidgets('goes on filling the line when a shot holds the time',
        (tester) async {
      final h = await pumpApp(tester);
      await press(tester, Icons.play_arrow);
      h.source.fire(120);

      // The clock of a run is a real one. Fake time makes it tick.
      Future<double> later() async {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 50));
        expect(filled(tester), closeTo(h.state.elapsedMs / 2000, 0.01));
        return filled(tester);
      }

      final first = await later();
      expect(first, inExclusiveRange(0, 1));
      final held = tester.widget<BigTimeDisplay>(number).timeMs;
      expect(await later(), greaterThan(first + 0.05));
      expect(tester.widget<BigTimeDisplay>(number).timeMs, held);
      await press(tester, Icons.stop);
    });

    testWidgets('counts the cycles up at their beeps', (tester) async {
      await pumpApp(
        tester,
        settings: _par.copyWith(parRepeatCount: 3, parIntervalMs: 0),
      );
      await press(tester, Icons.play_arrow);
      for (final cycle in [1, 2, 3]) {
        expect(inHeader(find.text('CYCLE $cycle OF 3')), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
      }
      expect(inHeader(find.text('CYCLE 3 OF 3')), findsOneWidget);
      await press(tester, Icons.stop);
    });

    testWidgets('leaves its time as large as it was after STOP',
        (tester) async {
      final h = await pumpApp(tester);
      Size digits(String time) => tester
          .getRect(find.descendant(of: number, matching: find.text(time)))
          .size;
      await press(tester, Icons.play_arrow);
      h.source.fire(5000);
      await tester.pump(const Duration(milliseconds: 200));
      final time = (h.state.lastShot!.timeMs / 1000).toStringAsFixed(2);
      final running = digits(time);
      expect(running.height, greaterThan(1.35 * 96));
      await press(tester, Icons.stop);
      await tester.pumpAndSettle();
      expect(find.text('TOTAL'), findsOneWidget);
      expect(digits(time).height, closeTo(running.height, 0.5));
    });

    for (final locale in kSupportedAppLocales) {
      final code = locale.code;
      // With this many dp the digits are never smaller than before issue #127,
      // but for 125 in the playlist at 130 %.
      for (final (scale, atLeast, inPlaylist) in [
        (1.0, 130, 130),
        (1.3, 130, 115),
        (2.0, 95, 60),
      ]) {
        final percent = (scale * 100).round();
        testWidgets('fits a small phone: $code, $percent % text',
            (tester) async {
          final h = await pumpApp(
            tester,
            settings: _par.copyWith(
              parDurationMs: 12500,
              parRepeatCount: 12,
              parIntervalMs: 4000,
            ),
            name: _longName,
            code: code,
            size: const Size(360, 640),
            textScale: scale,
          );

          /// With the header below [above], or at the top.
          Future<void> check(int atLeast, {Finder? above}) async {
            await press(tester, Icons.play_arrow);
            expect(h.phase, TimerPhase.running);
            expect(tester.takeException(), isNull);
            // On one line, so its height is that of the digits.
            final time = tester.getRect(
                find.descendant(of: number, matching: find.byType(FittedBox)));
            expect(time.height, greaterThan(atLeast));
            // The header keeps to its place, however large the text is.
            expect(tester.getRect(header).height, lessThanOrEqualTo(104.5));
            if (scale == 1) {
              expect(tester.getRect(header).size, tester.getSize(header));
            }
            expect(
                tester.getRect(header).top,
                greaterThanOrEqualTo(
                    above == null ? 24 : tester.getRect(above).bottom - 0.5));
            expect(tester.getRect(number).top,
                greaterThanOrEqualTo(tester.getRect(header).bottom - 0.5));
            expect(tester.getRect(number).bottom,
                lessThan(tester.getRect(find.byType(MicLevelMeter)).top));
            await press(tester, Icons.stop);
            await tester.pumpAndSettle();
          }

          await check(atLeast);
          h.container.read(playlistPlayerProvider.notifier).play(_routine);
          await tester.pumpAndSettle();
          await check(inPlaylist, above: find.byType(PlaylistBar));
        });
      }
    }
  });
}
