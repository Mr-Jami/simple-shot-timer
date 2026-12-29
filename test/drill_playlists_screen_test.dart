// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/hold_to_move_list.dart';

import 'timer_harness.dart';

final _par = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  parDurationMs: 2000,
));
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  stageDurationMs: 30000,
));

final _dots = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  parDurationMs: 5000,
));

void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// The haptics the app asked the phone for.
  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
  });

  /// Puts a finger on [what], holds it until the row lifts, moves it [by]
  /// as a finger moves and lets go.
  Future<void> holdAndMove(
    WidgetTester tester,
    Finder what,
    Offset by,
  ) async {
    final gesture = await tester.startGesture(tester.getCenter(what));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(by / 6);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Finder rowOf(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ListTile));

  /// How far it is from one row to the next.
  double rowHeight(WidgetTester tester, String upper, String lower) =>
      tester.getCenter(find.text(lower)).dy -
      tester.getCenter(find.text(upper)).dy;

  /// The actions that the row of [name] brings for a screen reader.
  Set<String> moves(WidgetTester tester, String name) => {
        for (final id in tester
                .getSemantics(find.ancestor(
                  of: find.text(name),
                  matching: find.byType(HoldToMoveRow),
                ))
                .getSemanticsData()
                .customSemanticsActionIds ??
            const <int>[])
          CustomSemanticsAction.getAction(id)!.label!,
      };

  /// Pumps the Drills tab over four saved drills (two par drills, a stage
  /// drill and a standard one) and [playlists].
  Future<ProviderContainer> pumpDrillsTab(
    WidgetTester tester, {
    List<DrillPlaylist> playlists = const [],
    ThemeData? theme,
  }) async {
    // Tall enough to show a playlist of four drills whole.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1100);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.saveDrills([
      CustomDrill(id: 1, name: 'Bill Drill', config: _par),
      CustomDrill(id: 2, name: 'Long stage', config: _stage),
      CustomDrill(
        id: 3,
        name: 'Free fire',
        config: DrillConfig.fromSettings(const AppSettings()),
      ),
      CustomDrill(id: 4, name: 'Dot drill', config: _dots),
    ]);
    await service.savePlaylists(playlists);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    final container = TimerHarness(prefs).container;

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(body: CustomDrillsScreen()),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Playlists').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    return container;
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('a new name is never reported as taken, $platform',
        (tester) async {
      // Issue #160: the dialog looked at the name again while it closed, and
      // found the playlist it had just made.
      final container = await pumpDrillsTab(
        tester,
        playlists: const [DrillPlaylist(id: 1, name: 'Routine', drillIds: [])],
        theme: buildAppTheme(
          Brightness.light,
          highContrast: false,
          platform: platform,
        ),
      );
      final taken = find.textContaining('already exists');
      await tester.tap(find.text('Playlists').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New playlist'));
      await tester.pumpAndSettle();
      // The keyboard, which goes with the dialog and has it built again.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);

      final field = find.byType(EditableText);
      await tester.enterText(field, 'Routine');
      await tester.pumpAndSettle();
      expect(taken, findsOneWidget, reason: 'one that is taken');

      // The last word underlined, as a keyboard with suggestions has it.
      tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: 'Warm up',
        selection: TextSelection.collapsed(offset: 7),
        composing: TextRange(start: 5, end: 7),
      ));
      await tester.pumpAndSettle();
      expect(taken, findsNothing);
      await tester.tap(find.text('Add'));
      tester.view.viewInsets = FakeViewPadding.zero;
      for (var ms = 0; ms < 800; ms += 16) {
        expect(taken, findsNothing, reason: '$ms ms after Add');
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(
        [for (final p in container.read(drillPlaylistsProvider)) p.name],
        ['Routine', 'Warm up'],
      );
    });
  }

  testWidgets('a drag down on the drills to add closes their sheet',
      (tester) async {
    await pumpDrillsTab(
      tester,
      playlists: const [
        DrillPlaylist(id: 1, name: 'Routine', drillIds: [1])
      ],
    );
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add drill'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.fling(find.text('Long stage'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets(
      'a playlist is made, filled, put in order, trimmed and played '
      'from the Drills tab (#89)', (tester) async {
    final container = await pumpDrillsTab(tester);

    // The saved drills show first; the playlists are one switch away, and
    // the heading follows.
    expect(find.text('Saved drills'), findsOneWidget);
    expect(find.text('Bill Drill'), findsOneWidget);
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    expect(find.text('Saved drills'), findsNothing);
    expect(find.text('Playlists'), findsNWidgets(2));
    expect(find.textContaining('No playlists yet'), findsOneWidget);
    expect(find.text('Bill Drill'), findsNothing);

    // New playlist: a name, and its page opens.
    await tester.tap(find.widgetWithText(FilledButton, 'New playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Warm-up');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Warm-up'), findsOneWidget);
    expect(find.text('Auto-play'), findsOneWidget);
    expect(find.text('Break between drills'), findsOneWidget);
    expect(
        find.textContaining('Add the drills you want to run'), findsOneWidget);

    // Add drills: par and stage drills, the same one twice if wanted. The
    // standard drill is listed, greyed out, with the reason below.
    await tester.tap(find.text('Add drill'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Standard drills have no last beep'),
        findsOneWidget);
    await tester.tap(find.text('Free fire'));
    await tester.tap(find.text('Bill Drill'));
    await tester.tap(find.text('Long stage'));
    await tester.tap(find.text('Dot drill'));
    await tester.tap(find.text('Bill Drill'));
    await tester.pumpAndSettle();
    expect(find.text('2×'), findsOneWidget);
    expect(find.text('1×'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();

    List<int> stored() =>
        container.read(drillPlaylistsProvider).single.drillIds;
    expect(stored(), [1, 2, 4, 1]);

    // Hold the first drill and move it below the second.
    final row = rowHeight(tester, 'Long stage', 'Dot drill');
    await holdAndMove(
      tester,
      find.text('Bill Drill').first,
      Offset(0, row * 1.2),
    );
    expect(stored(), [2, 1, 4, 1]);

    // Take the last Bill Drill out again, and switch auto-play off.
    await tester.tap(find.byTooltip('Remove from playlist').last);
    await tester.pumpAndSettle();
    expect(stored(), [2, 1, 4]);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Break between drills'), findsNothing);
    expect(container.read(drillPlaylistsProvider).single.autoPlay, isFalse);

    // PLAY: back to the tabs, the playlist playing with its first drill
    // loaded.
    await tester.tap(find.text('PLAY'));
    await tester.pumpAndSettle();
    final session = container.read(playlistPlayerProvider)!;
    expect(session.name, 'Warm-up');
    expect(
      session.steps.map((s) => s.name),
      ['Long stage', 'Bill Drill', 'Dot drill'],
    );
    expect(DrillConfig.fromSettings(container.read(settingsProvider)), _stage);
    expect(find.widgetWithText(AppBar, 'Warm-up'), findsNothing);
    expect(find.text('3 drills · Auto-play off'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets(
      'a playlist is renamed and deleted from its page, and a drill '
      'that is deleted leaves its playlists', (tester) async {
    final container = await pumpDrillsTab(tester, playlists: const [
      DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2]),
      DrillPlaylist(id: 2, name: 'Match prep', drillIds: [1]),
    ]);
    List<DrillPlaylist> playlists() => container.read(drillPlaylistsProvider);
    Future<void> openMenu() async {
      await tester.tap(find.byTooltip('Show menu').last);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    expect(find.text('2 drills · Auto-play, 10s break'), findsOneWidget);
    expect(find.text('1 drill · Auto-play, 10s break'), findsOneWidget);
    await tester.tap(find.text('Warm-up'));
    await tester.pumpAndSettle();

    // Rename: a name another playlist has is refused, a new one is taken.
    await openMenu();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'match  PREP');
    await tester.pump();
    expect(
        find.text('A playlist with this name already exists'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(playlists().first.name, 'Warm-up');
    await tester.enterText(find.byType(TextField), 'Evening');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Evening'), findsOneWidget);
    expect(playlists().first.name, 'Evening');

    // Delete: asked first, then the page closes and the list is one short.
    await openMenu();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete playlist?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    expect(playlists().single.name, 'Match prep');
    expect(container.read(customDrillsProvider), hasLength(4));

    // A drill that playlists run says so before it is deleted, and leaves
    // them with it.
    await tester.tap(find.text('Drills'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show menu').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('from your playlists too'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(container.read(customDrillsProvider).map((d) => d.name),
        ['Long stage', 'Free fire', 'Dot drill']);
    expect(playlists().single.drillIds, isEmpty);

    // One that is in no playlist is asked about in the usual words.
    await tester.tap(find.byTooltip('Show menu').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('from your playlists too'), findsNothing);
    expect(find.textContaining('will be removed'), findsOneWidget);
  });

  testWidgets(
      'saved drills are put in order by holding a row and moving it '
      '(#108)', (tester) async {
    final container = await pumpDrillsTab(tester);
    List<String> names() =>
        [for (final d in container.read(customDrillsProvider)) d.name];
    final row = rowHeight(tester, 'Bill Drill', 'Long stage');

    // A tap applies the drill, as it did, and marks it.
    await tester.tap(find.text('Long stage'));
    await tester.pumpAndSettle();
    expect(DrillConfig.fromSettings(container.read(settingsProvider)), _stage);
    expect(
      find.descendant(
        of: rowOf('Long stage'),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );

    // A swipe is no hold: nothing lifts and nothing moves.
    await tester.drag(find.text('Bill Drill'), Offset(0, row * 1.5));
    await tester.pumpAndSettle();
    expect(names(), ['Bill Drill', 'Long stage', 'Free fire', 'Dot drill']);
    expect(haptics, isEmpty);

    // Held, the first row lifts with a tick and goes below the third.
    await holdAndMove(tester, find.text('Bill Drill'), Offset(0, row * 2.2));
    expect(names(), ['Long stage', 'Free fire', 'Bill Drill', 'Dot drill']);
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
    // Saved the moment it is let go: there is nothing to confirm.
    expect(
      [
        for (final d in container.read(settingsServiceProvider).loadDrills())
          d.name,
      ],
      names(),
    );
    // The mark stays with its drill, and the drill stays loaded.
    expect(
      find.descendant(
        of: rowOf('Long stage'),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    // In the air the row stands on a surface of its own with an edge: on a
    // black page a shadow alone would not show that it has lifted.
    final scheme = Theme.of(tester.element(find.text('Dot drill'))).colorScheme;
    final lifted = find.byWidgetPredicate((widget) =>
        widget is Material &&
        widget.color == scheme.surfaceContainerHigh &&
        widget.shape ==
            Border.symmetric(horizontal: BorderSide(color: scheme.outline)));
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Dot drill')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(lifted, findsOneWidget);
    expect(
      find.descendant(of: lifted, matching: find.text('Dot drill')),
      findsOneWidget,
    );
    await hold.up();
    await tester.pumpAndSettle();
    expect(lifted, findsNothing);
    expect(names(), ['Long stage', 'Free fire', 'Bill Drill', 'Dot drill']);
    haptics.clear();

    // For a screen reader each row brings the actions that move it.
    final semantics = tester.ensureSemantics();
    expect(moves(tester, 'Long stage'), {'Move down', 'Move to the end'});
    expect(
      moves(tester, 'Free fire'),
      {'Move to the start', 'Move up', 'Move down', 'Move to the end'},
    );
    expect(moves(tester, 'Dot drill'), {'Move to the start', 'Move up'});
    semantics.dispose();

    // A hold that starts on a row's menu button moves the row as well,
    // and opens neither the menu nor a tooltip.
    await holdAndMove(
      tester,
      find.byTooltip('Show menu').first,
      Offset(0, row * 1.2),
    );
    expect(names(), ['Free fire', 'Long stage', 'Bill Drill', 'Dot drill']);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Show menu'), findsNothing);
    // A tap on it still opens the menu.
    await tester.tap(find.byTooltip('Show menu').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets(
      'playlists are put in order the same way, and a held play button '
      'plays nothing (#108)', (tester) async {
    final container = await pumpDrillsTab(tester, playlists: const [
      DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2]),
      DrillPlaylist(id: 2, name: 'Match prep', drillIds: [1]),
      DrillPlaylist(id: 3, name: 'Cool-down', drillIds: [4]),
    ]);
    List<String> names() =>
        [for (final p in container.read(drillPlaylistsProvider)) p.name];
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    final row = rowHeight(tester, 'Warm-up', 'Match prep');

    await holdAndMove(tester, find.text('Warm-up'), Offset(0, row * 1.2));
    expect(names(), ['Match prep', 'Warm-up', 'Cool-down']);
    expect(
      [
        for (final p in container.read(settingsServiceProvider).loadPlaylists())
          p.name,
      ],
      names(),
    );

    // Held on its play button, the last one goes to the top and nothing
    // starts playing.
    await holdAndMove(
      tester,
      find.byTooltip('Play').last,
      Offset(0, -row * 2.2),
    );
    expect(names(), ['Cool-down', 'Match prep', 'Warm-up']);
    expect(container.read(playlistPlayerProvider), isNull);

    // A tap opens a playlist, and a tap on its button plays it.
    await tester.tap(find.text('Cool-down'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Cool-down'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Play').first);
    await tester.pumpAndSettle();
    expect(container.read(playlistPlayerProvider)!.name, 'Cool-down');

    // Moved while it plays, it plays on and keeps its mark.
    await holdAndMove(tester, find.text('Cool-down'), Offset(0, row * 1.2));
    expect(names(), ['Match prep', 'Cool-down', 'Warm-up']);
    expect(container.read(playlistPlayerProvider)!.name, 'Cool-down');
    expect(
      find.descendant(
        of: rowOf('Cool-down'),
        matching: find.byIcon(Icons.play_circle),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'on its page a drill moves when its row is held, and only then: the '
      'remove button is all there is at its end (#108, #128)', (tester) async {
    final container = await pumpDrillsTab(tester, playlists: const [
      DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2, 4]),
    ]);
    List<int> stored() =>
        container.read(drillPlaylistsProvider).single.drillIds;
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warm-up'));
    await tester.pumpAndSettle();
    final row = rowHeight(tester, 'Bill Drill', 'Long stage');

    await holdAndMove(tester, find.text('Bill Drill'), Offset(0, row * 1.2));
    expect(stored(), [2, 1, 4]);
    expect(haptics, hasLength(1));

    // Held on its remove button, a drill is moved and not removed.
    await holdAndMove(
      tester,
      find.byTooltip('Remove from playlist').last,
      Offset(0, -row * 1.2),
    );
    expect(stored(), [2, 4, 1]);

    // No handle beside it, and a swipe that starts there is no hold: the
    // drill is neither moved nor removed.
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    await tester.timedDrag(
      find.byTooltip('Remove from playlist').first,
      Offset(0, row * 1.2),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(stored(), [2, 4, 1]);
    expect(haptics, hasLength(2));

    // A screen reader moves the drills with the actions of their rows.
    final semantics = tester.ensureSemantics();
    expect(moves(tester, 'Long stage'), {'Move down', 'Move to the end'});
    expect(
      moves(tester, 'Dot drill'),
      {'Move to the start', 'Move up', 'Move down', 'Move to the end'},
    );
    expect(moves(tester, 'Bill Drill'), {'Move to the start', 'Move up'});
    semantics.dispose();

    // A tap on the remove button removes.
    await tester.tap(find.byTooltip('Remove from playlist').first);
    await tester.pumpAndSettle();
    expect(stored(), [4, 1]);
  });

  testWidgets(
      'a playlist gets notes on a page of their own, which asks before '
      'it throws changes away (#108)', (tester) async {
    final container = await pumpDrillsTab(tester, playlists: const [
      DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2]),
    ]);
    String notes() => container.read(drillPlaylistsProvider).single.notes;
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
    }

    const written = 'Two targets at 7 m.\n\nDraw, two each.';

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warm-up'));
    await tester.pumpAndSettle();

    // None yet: one quiet button at the top of the page.
    expect(find.text('NOTES'), findsNothing);
    expect(
      tester.getCenter(find.text('Add notes')).dy,
      lessThan(tester.getCenter(find.text('Auto-play')).dy),
    );

    await tester.tap(find.text('Add notes'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Notes'), findsOneWidget);
    expect(
      find.text('Setup, distances, what to shoot in each drill'),
      findsOneWidget,
    );
    expect(find.text('0/500'), findsOneWidget);

    // Closed as it was opened: no question, nothing stored.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.widgetWithText(AppBar, 'Warm-up'), findsOneWidget);
    expect(notes(), isEmpty);

    // Written and saved: trimmed, with its line breaks.
    await tester.tap(find.text('Add notes'));
    await tester.pumpAndSettle();
    await type('  $written ');
    expect(find.text('${written.length + 3}/500'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(notes(), written);
    expect(
      container.read(settingsServiceProvider).loadPlaylists().single.notes,
      written,
    );
    // In full on the page, as text and not as a field, above Auto-play.
    expect(find.text('NOTES'), findsOneWidget);
    expect(find.text(written), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Add notes'), findsNothing);
    expect(
      tester.getCenter(find.text(written)).dy,
      lessThan(tester.getCenter(find.text('Auto-play')).dy),
    );
    // The rest of the playlist is what it was.
    expect(container.read(drillPlaylistsProvider).single.drillIds, [1, 2]);

    // Opened with what is stored; changed, then closed: asked first.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      written,
    );
    await type('Something else');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Notes'), findsOneWidget);
    expect(find.text('Something else'), findsOneWidget);

    // Back asks the same, and Discard leaves the notes as they were.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Warm-up'), findsOneWidget);
    expect(notes(), written);

    // Blanks at the end are no change: it closes without a question.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await type('$written  \n');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.widgetWithText(AppBar, 'Warm-up'), findsOneWidget);

    // The field stops at 500 characters.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await type('a' * 600);
    expect(find.text('500/500'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'a' * 500,
    );

    // Saved empty, the notes are gone and the button is back.
    await type('   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(notes(), isEmpty);
    expect(find.text('Add notes'), findsOneWidget);
    expect(find.text('NOTES'), findsNothing);
  });

  testWidgets(
      'text put into nearly full notes is cut to fit, and the end of the '
      'notes stays (#108)', (tester) async {
    // 490 characters on three lines: room for ten more.
    final stored = '${'A' * 240}\n${'B' * 234}\nThe end stays.';
    final container = await pumpDrillsTab(tester, playlists: [
      DrillPlaylist(id: 1, name: 'Warm-up', notes: stored, drillIds: [1, 2]),
    ]);
    String text() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warm-up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    expect(text(), stored);
    expect(find.text('490/500'), findsOneWidget);

    // Fifteen characters pasted at the start of the second line.
    const pasted = 'fifteen letters';
    tester.testTextInput.updateEditingValue(TextEditingValue(
      text: stored.replaceRange(241, 241, pasted),
      selection: const TextSelection.collapsed(offset: 241 + 15),
    ));
    await tester.pump();

    final fitted = stored.replaceRange(241, 241, 'fifteen le');
    expect(text(), fitted);
    expect(find.text('500/500'), findsOneWidget);

    // A word replaced by a longer one, in the first line of the full notes.
    tester.testTextInput.updateEditingValue(TextEditingValue(
      text: fitted.replaceRange(0, 4, 'Longer'),
      selection: const TextSelection.collapsed(offset: 6),
    ));
    await tester.pump();
    expect(text(), fitted.replaceRange(0, 4, 'Long'));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = container.read(drillPlaylistsProvider).single.notes;
    expect(saved, fitted.replaceRange(0, 4, 'Long'));
    expect(saved, endsWith('\nThe end stays.'));
  });

  testWidgets(
      'long notes show their first six lines and open in place, so the '
      'drills stay on the first screen (#108)', (tester) async {
    // Twelve lines, each short enough to stay one line.
    final long = [for (var i = 1; i <= 12; i++) 'Station $i'].join('\n');
    const short = 'Line one\nLine two';
    await pumpDrillsTab(tester, playlists: [
      DrillPlaylist(
          id: 1, name: 'Warm-up', notes: long, drillIds: const [1, 2]),
      const DrillPlaylist(id: 2, name: 'Short', notes: short, drillIds: [1]),
    ]);
    Text shown(String notes) => tester.widget<Text>(find.text(notes));
    double height() => tester.getSize(find.text(long)).height;

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warm-up'));
    await tester.pumpAndSettle();
    expect(shown(long).maxLines, 6);
    final closed = height();

    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(shown(long).maxLines, isNull);
    expect(height(), closed * 2);
    expect(find.text('Show more'), findsNothing);

    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(shown(long).maxLines, 6);
    expect(height(), closed);

    // Notes that fit are shown whole, with no button.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Short'));
    await tester.pumpAndSettle();
    expect(shown(short).maxLines, isNull);
    expect(find.text('Show more'), findsNothing);
    expect(find.text('Show less'), findsNothing);
  });
}
