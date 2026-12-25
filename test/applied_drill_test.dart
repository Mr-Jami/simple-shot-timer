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
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/widgets/playlist_bar.dart';

import 'timer_harness.dart';

/// Drills with the same values (issue #112): the one that was tapped is
/// shown as selected, in the Drills list and on the Timer tab.

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

final _par = DrillConfig.fromSettings(const AppSettings(
  delayMode: DelayMode.instant,
  drillMode: DrillMode.par,
));

const _playlist = DrillPlaylist(id: 1, name: 'Routine', drillIds: [1, 2]);

void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// Pumps the app's tabs over the drills "Upper" and "Lower", which differ
  /// in their names only, and a playlist of the two.
  Future<TimerHarness> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.saveDrills([
      CustomDrill(id: 1, name: 'Upper', config: _par),
      CustomDrill(id: 2, name: 'Lower', config: _par),
    ]);
    await service.savePlaylists([_playlist]);
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MainShell(),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Ready').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> openTab(WidgetTester tester, IconData icon) async {
    await tester.tap(find.byIcon(icon));
    await tester.pumpAndSettle();
  }

  Future<void> openDrills(WidgetTester tester) =>
      openTab(tester, Icons.bookmarks_outlined);
  Future<void> openTimer(WidgetTester tester) =>
      openTab(tester, Icons.timer_outlined);

  /// The drills with a checkmark in the list on screen.
  List<String> checked(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(find.ancestor(
          of: find.byIcon(Icons.check_circle),
          matching: find.byType(ListTile),
        )))
          (tile.title! as Text).data!,
      ];

  /// The name on the Timer tab's drill chip.
  String chip(WidgetTester tester) => tester
      .widget<Text>(find.descendant(
        of: find
            .ancestor(
              of: find.byIcon(Icons.bookmark),
              matching: find.byType(Row),
            )
            .first,
        matching: find.byType(Text),
      ))
      .data!;

  testWidgets('the tapped one has the checkmark and is named on the Timer tab',
      (tester) async {
    await pumpApp(tester);
    await openDrills(tester);
    expect(checked(tester), isEmpty);

    for (final name in ['Lower', 'Upper', 'Lower']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(checked(tester), [name]);
      await openTimer(tester);
      expect(chip(tester), name);
      await openDrills(tester);
    }
  });

  testWidgets('tapping one while a playlist is at the other ends the playlist',
      (tester) async {
    final h = await pumpApp(tester);
    h.container.read(playlistPlayerProvider.notifier).play(_playlist);
    await tester.pumpAndSettle();
    expect(find.byType(PlaylistBar), findsOneWidget);
    expect(chip(tester), 'Upper');

    await openDrills(tester);
    expect(checked(tester), ['Upper']);
    await tester.tap(find.text('Lower'));
    await tester.pumpAndSettle();
    expect(checked(tester), ['Lower']);

    await openTimer(tester);
    expect(find.byType(PlaylistBar), findsNothing);
    expect(chip(tester), 'Lower');
  });
}
