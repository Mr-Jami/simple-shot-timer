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
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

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

  /// Pumps the Drills tab over four saved drills (two par drills, a stage
  /// drill and a standard one) and [playlists].
  Future<ProviderContainer> pumpDrillsTab(
    WidgetTester tester, {
    List<DrillPlaylist> playlists = const [],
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
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: CustomDrillsScreen()),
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

    // Drag the first drill below the second by its handle.
    final handles = find.byIcon(Icons.drag_handle);
    final rowHeight =
        tester.getCenter(handles.at(1)).dy - tester.getCenter(handles.at(0)).dy;
    await tester.timedDrag(
      handles.first,
      Offset(0, rowHeight * 1.2),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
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
}
