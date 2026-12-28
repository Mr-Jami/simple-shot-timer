// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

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
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/string_provider.dart';
import 'package:simple_shot_timer/screens/history_screen.dart';
import 'package:simple_shot_timer/screens/home_screen.dart';
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/big_time_display.dart';
import 'package:simple_shot_timer/widgets/playlist_bar.dart';
import 'package:simple_shot_timer/widgets/spoken_text.dart';
import 'package:simple_shot_timer/widgets/string_tile.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// What every failing call here throws. No screen may show any of it.
final _raw = Exception('raw text of the database');

/// Saved strings that can be read, or not.
class _Db implements DatabaseService {
  bool failReads = false;
  bool failDeletes = false;
  int reads = 0;

  final strings = [
    TimerString(
      id: 1,
      createdAt: DateTime(2026, 12, 24, 10),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [Shot(id: 1, stringId: 1, index: 0, timeMs: 1250)],
      label: 'Run 1',
    ),
  ];

  @override
  Future<List<TimerString>> listStrings(
      {int limit = 200, int offset = 0}) async {
    reads++;
    if (failReads) throw _raw;
    return [...strings];
  }

  /// What the timer saves, for a test that opens it in Review.
  MemoryStore? store;

  @override
  Future<TimerString?> getString(int id) async {
    reads++;
    if (failReads) throw _raw;
    return (store?.strings ?? strings).singleWhere((s) => s.id == id);
  }

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) =>
      store!.replaceShots(stringId, shots);

  @override
  Future<void> deleteAll() async {
    if (failDeletes) throw _raw;
    strings.clear();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A drill with a last beep: a playlist plays no other.
final _drill = CustomDrill(
  id: 1,
  name: 'Bill Drill',
  config: DrillConfig.fromSettings(const AppSettings(
      delayMode: DelayMode.instant, drillMode: DrillMode.par)),
);
const _routine = DrillPlaylist(id: 1, name: 'Routine', drillIds: [1]);

const _saveFailed = 'The string couldn’t be saved.';
const _full = 'Your phone’s storage is full. Free up some space and try again.';

/// Issue #120: what fails is said in the user's language, with one thing to
/// do about it, and never with the text of the error.
void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  late _Db db;
  setUp(() => db = _Db());

  /// Pumps [page] on a small phone, set to an instant start.
  Future<TimerHarness> pump(
    WidgetTester tester,
    Widget page, {
    String code = 'en',
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    // The status bar, and the bar with the three buttons.
    const bars = FakeViewPadding(top: 24 * 3, bottom: 48 * 3);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await SettingsService(prefs).saveDrills([_drill]);
    await SettingsService(prefs).savePlaylists([_routine]);
    final h = TimerHarness(prefs, overrides: [
      databaseProvider.overrideWithValue(db),
    ]);
    await h.container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(delayMode: DelayMode.instant));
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
        home: page is ReviewScreen
            ? page
            : Scaffold(
                body: page,
                // The room the tab bar takes in the app.
                bottomNavigationBar:
                    const SafeArea(child: SizedBox(height: 72)),
              ),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.byWidget(page).evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  /// A run with one shot in it, up to the result.
  Future<void> run(WidgetTester tester, TimerHarness h) async {
    h.timer.start();
    await tester.pump(const Duration(milliseconds: 50));
    h.source.fire(5000);
    await tester.pump(const Duration(milliseconds: 50));
    h.timer.stop();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(h.phase, TimerPhase.finished);
  }

  /// How often the text on the page has been said again after a try that
  /// failed like the one before.
  int told(WidgetTester tester) =>
      tester.widget<SpokenText>(find.byType(SpokenText)).round;

  void expectNoRawText(WidgetTester tester) {
    expect(find.textContaining('raw text'), findsNothing);
    expect(find.textContaining('xception'), findsNothing);
    expect(tester.takeException(), isNull);
  }

  group('Timer', () {
    testWidgets('a string that could not be saved can be saved with a tap',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.store
        ..failInserts = true
        ..failure = _raw;
      await run(tester, h);

      expect(find.text(_saveFailed), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expectNoRawText(tester);
      // It covers nothing: START is there for the next string, and a shot
      // can still be added.
      expect(find.text('START').hitTestable(), findsOneWidget);
      expect(find.text('Add shot').hitTestable(), findsOneWidget);

      // It stays for as long as it is so.
      await tester.pump(const Duration(minutes: 1));
      expect(told(tester), 0);
      await tap(tester, 'Try again');
      expect(find.text(_saveFailed), findsOneWidget);
      expect(told(tester), 1, reason: 'the tap did something');

      h.store.failInserts = false;
      await tap(tester, 'Try again');
      expect(find.text(_saveFailed), findsNothing);
      expect(find.textContaining('Saved '), findsOneWidget);
      expect(h.store.strings.single.shots, hasLength(1));
      expectNoRawText(tester);
    });

    testWidgets('a start that failed says so over START, until the next one',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.source.failStart = true;
      h.timer.start();
      await tester.pumpAndSettle();
      final said = find.text('Could not start the microphone. '
          'Close other apps that use it and try again.');
      expect(said, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('START').hitTestable(), findsOneWidget);
      expect(find.text('Try again'), findsNothing, reason: 'START does it');
      expectNoRawText(tester);

      // It goes with the tab, and with a start that works.
      h.timer.resetIfFinished();
      await tester.pumpAndSettle();
      expect(said, findsNothing);
      h.timer.start();
      await tester.pumpAndSettle();
      expect(said, findsOneWidget);
      h.source.failStart = false;
      await run(tester, h);
      expect(said, findsNothing);
    });

    testWidgets('the text is read out, and once more after a failed try',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await pump(tester, const HomeScreen());
      h.store.failInserts = true;
      await run(tester, h);
      final node = tester.getSemantics(find.text(_saveFailed));
      expect(node, isSemantics(isLiveRegion: true));
      await tap(tester, 'Try again');
      // Another node, for which a screen reader speaks again.
      final next = tester.getSemantics(find.text(_saveFailed));
      expect(next, isSemantics(isLiveRegion: true));
      expect(next.id, isNot(node.id));
      semantics.dispose();
    });

    testWidgets('it says when the storage is full', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.store
        ..failInserts = true
        ..failure = const FileSystemException('raw text', '', OSError('', 28));
      await run(tester, h);
      expect(find.text('$_saveFailed $_full'), findsOneWidget);
      expectNoRawText(tester);
    });

    testWidgets('a shot that could not be added does not pass for saved',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      await run(tester, h);
      expect(find.textContaining('Saved '), findsOneWidget);

      h.store.failReplaces = true;
      await h.timer.addShotAfterRun(700);
      await tester.pumpAndSettle();
      expect(find.text(_saveFailed), findsOneWidget);
      expect(find.textContaining('Saved '), findsNothing);

      h.store.failReplaces = false;
      await tap(tester, 'Try again');
      expect(find.text(_saveFailed), findsNothing);
      expect(find.textContaining('Saved '), findsOneWidget);
      expect(h.store.strings.single.shots, hasLength(2));
    });

    testWidgets('trying again keeps what was changed in Review meanwhile',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      db.store = h.store;
      await run(tester, h);
      h.store.failReplaces = true;
      await h.timer.addShotAfterRun(700);
      await tester.pumpAndSettle();
      h.store.failReplaces = false;

      /// Opens Review with the shots in view, below the fields.
      Future<void> review() async {
        await tap(tester, 'Review');
        await tester.drag(find.byType(ListView), const Offset(0, -1000));
        await tester.pumpAndSettle();
      }

      // Review shows the string without the shot, and changes the other.
      await review();
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        '1.50',
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Save');
      await tester.pageBack();
      await tester.pumpAndSettle();
      int total() =>
          tester.widget<BigTimeDisplay>(find.byType(BigTimeDisplay)).timeMs;
      expect(total(), 1500, reason: 'the result follows');
      expect(find.text(_saveFailed), findsOneWidget);

      await tap(tester, 'Try again');
      expect(find.text(_saveFailed), findsNothing);
      expect(total(), 1500);
      expect([for (final s in h.store.strings.single.shots) s.timeMs],
          [700, 1500]);

      // Review has the shot now: a change there does not lose it.
      await review();
      expect(find.widgetWithText(ListTile, '0.70s'), findsOneWidget);
      expect(find.widgetWithText(ListTile, '1.50s'), findsOneWidget);
    });

    testWidgets('a history that cannot be read does not break the tab',
        (tester) async {
      db.failReads = true;
      final h = await pump(tester, const HomeScreen());
      expect(find.text('Ready'), findsOneWidget);
      expect(find.byType(ErrorWidget), findsNothing);
      expectNoRawText(tester);
      await run(tester, h);
      expect(h.store.strings, hasLength(1));
      expectNoRawText(tester);
    });
  });

  group('History', () {
    testWidgets('a list that cannot be read can be read again', (tester) async {
      db.failReads = true;
      await pump(tester, const HistoryScreen());
      expect(find.text('Your strings couldn’t be loaded.'), findsOneWidget);
      expectNoRawText(tester);

      // There is nothing to export.
      bool canExport() => tester
          .widget<PopupMenuItem<String>>(
              find.widgetWithText(PopupMenuItem<String>, 'Export all to CSV'))
          .enabled;
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(canExport(), isFalse);
      await tester.tapAt(const Offset(20, 400)); // closes the menu
      await tester.pumpAndSettle();

      final before = db.reads;
      await tap(tester, 'Try again');
      expect(db.reads, before + 1);
      expect(find.text('Your strings couldn’t be loaded.'), findsOneWidget);
      expect(told(tester), 1, reason: 'the tap did something');

      db.failReads = false;
      await tap(tester, 'Try again');
      expect(find.byType(StringTile), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(canExport(), isTrue);
      expectNoRawText(tester);
    });

    testWidgets('Clear all says when it did not work', (tester) async {
      await pump(tester, const HistoryScreen());
      db.failDeletes = true;
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tap(tester, 'Clear all…');
      await tap(tester, 'Delete all');
      expect(find.text('The strings couldn’t be deleted. Try again.'),
          findsOneWidget);
      expect(find.byType(StringTile), findsOneWidget);
      expectNoRawText(tester);
    });
  });

  testWidgets('Review: a string that cannot be read can be read again',
      (tester) async {
    db.failReads = true;
    await pump(tester, const ReviewScreen(stringId: 1));
    expect(find.text('This string couldn’t be loaded.'), findsOneWidget);
    expectNoRawText(tester);
    // There is nothing to share, or to delete, yet.
    IconButton share() => tester
        .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.share_outlined));
    expect(share().onPressed, isNull);
    expect(find.byType(PopupMenuButton<bool>), findsNothing);

    await tap(tester, 'Try again');
    expect(find.text('This string couldn’t be loaded.'), findsOneWidget);
    expect(told(tester), 1, reason: 'the tap did something');

    db.failReads = false;
    await tap(tester, 'Try again');
    expect(find.widgetWithText(TextField, 'Run 1'), findsOneWidget);
    expect(share().onPressed, isNotNull);
    expect(find.byType(PopupMenuButton<bool>), findsOneWidget);
    expectNoRawText(tester);

    // Read again later, and not to be read then: the page is the same as
    // the one that never came up.
    db.failReads = true;
    ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)))
        .invalidate(stringByIdProvider(1));
    await tester.pumpAndSettle();
    expect(find.text('This string couldn’t be loaded.'), findsOneWidget);
    expect(share().onPressed, isNull);
    expect(find.byType(PopupMenuButton<bool>), findsNothing);
  });

  group('on a small phone with large text', () {
    /// How high the time stands on the screen, its label included.
    double timeHeight(WidgetTester tester) =>
        tester.getRect(find.byType(BigTimeDisplay)).height;

    for (final locale in kSupportedAppLocales) {
      final code = locale.code;

      /// A string that could not be saved for want of storage: the longest
      /// text of the panel.
      Future<TimerHarness> unsaved(WidgetTester tester,
          {bool playlist = false}) async {
        final h =
            await pump(tester, const HomeScreen(), code: code, textScale: 1.3);
        h.store
          ..failInserts = true
          ..failure = const FileSystemException('', '', OSError('', 28));
        if (playlist) {
          h.container.read(playlistPlayerProvider.notifier).play(_routine);
          await tester.pumpAndSettle();
        }
        await run(tester, h);
        return h;
      }

      testWidgets('$code: the panel leaves a result that can be read',
          (tester) async {
        await unsaved(tester);
        final home = tester.element(find.byType(HomeScreen));
        expect(
          find.text('${home.tr('errors.saveFailed')} '
              '${home.tr('errors.storageFull')}'),
          findsOneWidget,
        );
        expect(find.text(home.tr('common.tryAgain')).hitTestable(),
            findsOneWidget);
        // Well above the 14 dp of the text around it.
        expect(timeHeight(tester), greaterThan(70));
        expect(find.text(home.tr('home.stat.shots')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$code: the same under a playlist', (tester) async {
        await unsaved(tester, playlist: true);
        final home = tester.element(find.byType(HomeScreen));
        expect(find.byType(PlaylistBar), findsOneWidget);
        expect(find.text(home.tr('common.tryAgain')).hitTestable(),
            findsOneWidget);
        // The least it ever gets.
        expect(timeHeight(tester), greaterThan(32));
        expect(tester.takeException(), isNull);
      });

      testWidgets('$code: once saved, the result has its buttons back',
          (tester) async {
        final h = await unsaved(tester);
        final home = tester.element(find.byType(HomeScreen));
        final addShot = find.text(home.tr('home.addShot'));
        expect(addShot, findsNothing);
        h.store.failInserts = false;
        await tap(tester, home.tr('common.tryAgain'));
        expect(addShot.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$code: a start that failed, under a playlist',
          (tester) async {
        final h =
            await pump(tester, const HomeScreen(), code: code, textScale: 1.3);
        h.container.read(playlistPlayerProvider.notifier).play(_routine);
        h.source.failStart = true;
        h.timer.start();
        await tester.pumpAndSettle();
        final home = tester.element(find.byType(HomeScreen));
        expect(find.text(home.tr('errors.micStartFailed')), findsOneWidget);
        expect(find.byType(PlaylistBar), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$code: History that cannot be read, at 200 %',
          (tester) async {
        db.failReads = true;
        await pump(tester, const HistoryScreen(), code: code, textScale: 2);
        final history = tester.element(find.byType(HistoryScreen));
        expect(find.text(history.tr('history.loadFailed')), findsOneWidget);
        expect(find.text(history.tr('common.tryAgain')).hitTestable(),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
