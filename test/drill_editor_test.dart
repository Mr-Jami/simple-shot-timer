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
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

import 'drill_controls_driver.dart';
import 'timer_harness.dart';

/// The drill editor (issue #107) from its three ways in: New drill and Edit
/// on the Drills tab, and New drill in a playlist's Add drill sheet.

final _par = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  parDurationMs: 2000,
));
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  stageDurationMs: 30000,
));
final _standard = DrillConfig.fromSettings(const AppSettings());

/// Settings that are none of the saved drills, every drill value away from
/// its default.
const _tuned = AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.fixed,
  fixedDelayMs: 1500,
  randomDelayMinMs: 800,
  randomDelayMaxMs: 3200,
  parDurationMs: 3500,
  parRepeatCount: 3,
  parIntervalMs: 6000,
  stageDurationMs: 45000,
  sensitivityPercent: 33,
);

void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  late SharedPreferences prefs;
  late ProviderContainer container;

  List<CustomDrill> drills() => container.read(customDrillsProvider);
  List<CustomDrill> storedDrills() => SettingsService(prefs).loadDrills();
  DrillConfig settingsDrill() =>
      DrillConfig.fromSettings(container.read(settingsProvider));

  /// Everything the phone stores but the drills and the playlists.
  Map<String, Object?> storedSettings() => {
        for (final key in prefs.getKeys())
          if (!key.contains('custom_drills') &&
              !key.contains('drill_playlists'))
            key: prefs.get(key),
      };

  /// Pumps the Drills tab over [settings], [saved] and [playlists], tall
  /// enough to show the editor whole.
  Future<void> pumpDrillsTab(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
    List<CustomDrill>? saved,
    List<DrillPlaylist> playlists = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1600);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.save(settings);
    await service.saveDrills(saved ??
        [
          CustomDrill(id: 1, name: 'Bill Drill', config: _par),
          CustomDrill(id: 2, name: 'Long stage', config: _stage),
          CustomDrill(id: 3, name: 'Free fire', config: _standard),
        ]);
    await service.savePlaylists(playlists);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    container = TimerHarness(prefs).container;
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
  }

  bool chosen(WidgetTester tester, String label) =>
      tester.widget<ChoiceChip>(chip(label)).selected;

  Future<void> name(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  final save = find.widgetWithText(TextButton, 'Save');
  bool canSave(WidgetTester tester) =>
      tester.widget<TextButton>(save).onPressed != null;
  final useCurrent = find.widgetWithText(TextButton, 'Use current settings');

  Future<void> openMenuOf(WidgetTester tester, String drill) async {
    await tester.tap(find.descendant(
      of: find.ancestor(of: find.text(drill), matching: find.byType(ListTile)),
      matching: find.byIcon(Icons.more_vert),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, String drill) async {
    await openMenuOf(tester, drill);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Edit drill'), findsOneWidget);
  }

  Future<void> openNew(WidgetTester tester) async {
    await tester.tap(find.byTooltip('New drill'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);
  }

  group('New drill on the Drills tab', () {
    testWidgets(
        'starts from the current settings, is saved at the end of the '
        'list and leaves the settings alone', (tester) async {
      await pumpDrillsTab(tester, settings: _tuned);
      final settingsBefore = storedSettings();
      // The settings are among what is compared at the end.
      expect(settingsBefore, containsPair('par_duration_ms', 3500));
      expect(settingsBefore, containsPair('sensitivity_percent', 33));
      final drillBefore = settingsDrill();

      await openNew(tester);
      // No name yet, so nothing to save; and no keyboard over the controls.
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(canSave(tester), isFalse);
      // A new drill has nothing of its own to compare the settings with.
      expect(useCurrent, findsNothing);
      // The controls of Timer setup, over the settings as they are.
      expect(chosen(tester, 'Par'), isTrue);
      expect(chosen(tester, 'Fixed'), isTrue);
      expect(readout('Fixed delay', '1.5s'), findsOneWidget);
      expect(readout('Duration', '3.5s'), findsOneWidget);
      expect(readout('Repeat count', '3 beeps'), findsOneWidget);
      expect(readout('Interval between beeps', '6.0s'), findsOneWidget);
      expect(find.text('Random min'), findsNothing);
      expect(find.text('STAGE TIME'), findsNothing);
      // The sensitivity comes last, under its own heading.
      expect(readout('Sensitivity', '33%'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('SHOT DETECTION')).dy,
        greaterThan(tester.getTopLeft(find.text('PAR TIME')).dy),
      );

      // Set it up: a stage drill with a random start, less sensitive.
      await pick(tester, 'Stage');
      expect(find.text('PAR TIME'), findsNothing);
      expect(readout('Duration', '45s'), findsOneWidget);
      await slide(tester, 'Duration', 90000);
      await pick(tester, 'Random');
      await slide(tester, 'Random min', 5000);
      expect(readout('Random max', '5.0s'), findsOneWidget);
      await slide(tester, 'Sensitivity', 12);
      // Still nothing to save without a name.
      expect(canSave(tester), isFalse);
      await name(tester, '  El  Presidente ');
      expect(canSave(tester), isTrue);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsNothing);
      expect(find.text('Saved “El Presidente”'), findsOneWidget);

      expect(drills().map((d) => d.name),
          ['Bill Drill', 'Long stage', 'Free fire', 'El Presidente']);
      final made = storedDrills().last;
      expect(made.id, 4);
      expect(
        made.config,
        drillBefore.copyWith(
          drillMode: DrillMode.stage,
          stageDurationMs: 90000,
          delayMode: DelayMode.random,
          randomDelayMinMs: 5000,
          randomDelayMaxMs: 5000,
          sensitivityPercent: 12,
        ),
      );
      // The timer runs what it ran before.
      expect(settingsDrill(), drillBefore);
      expect(storedSettings(), settingsBefore);
    });

    testWidgets('a name another drill has is turned down as it is typed',
        (tester) async {
      await pumpDrillsTab(tester);
      await openNew(tester);

      await name(tester, ' bill  DRILL ');
      expect(
          find.text('A drill with this name already exists'), findsOneWidget);
      expect(canSave(tester), isFalse);
      // Nothing happens on a Save that is not there.
      await tester.tap(save, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);

      await name(tester, 'Bill Drill 2');
      expect(find.text('A drill with this name already exists'), findsNothing);
      expect(canSave(tester), isTrue);
      // Blanks alone are no name.
      await name(tester, '   ');
      expect(find.text('A drill with this name already exists'), findsNothing);
      expect(canSave(tester), isFalse);
      expect(drills(), hasLength(3));
    });

    testWidgets('a name is as long as a name gets, and no longer',
        (tester) async {
      await pumpDrillsTab(tester);
      await openNew(tester);

      await name(tester, 'x' * (CustomDrill.maxNameLength + 5));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'x' * CustomDrill.maxNameLength);
      // Put in before the end of a full name, new text does not push the
      // end out: it is the new text that is cut.
      final full = '${'a' * (CustomDrill.maxNameLength - 3)}end';
      await name(tester, full);
      await tester.showKeyboard(find.byType(TextField));
      tester.testTextInput.updateEditingValue(TextEditingValue(
        text: 'NEW$full',
        selection: const TextSelection.collapsed(offset: 3),
      ));
      await tester.pump();
      expect(field.controller!.text, full);
    });

    testWidgets('a name taken while the page was open is turned down at Save',
        (tester) async {
      await pumpDrillsTab(tester);
      await openNew(tester);
      await name(tester, 'Fresh');
      expect(canSave(tester), isTrue);

      // A drill someone shared is added over the open page.
      await container
          .read(customDrillsProvider.notifier)
          .addAll([(name: 'Fresh', config: _stage)]);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);
      expect(
          find.text('A drill with this name already exists'), findsOneWidget);
      expect(canSave(tester), isFalse);
      expect(drills().where((d) => d.name == 'Fresh'), hasLength(1));
    });

    testWidgets('the empty tab says what to make and has the button for it',
        (tester) async {
      await pumpDrillsTab(tester, saved: const []);
      expect(
        find.text('No saved drills yet. Create one to reuse it in one tap.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'New drill'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);

      await name(tester, 'First');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(storedDrills().single.name, 'First');
      expect(storedDrills().single.config, _standard);
      // It is what the settings hold, so it is the active drill at once.
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });
  });

  group('closing the editor', () {
    testWidgets('with nothing changed it just closes', (tester) async {
      await pumpDrillsTab(tester);
      await openNew(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.widgetWithText(AppBar, 'New drill'), findsNothing);

      // The same for a saved drill, and for Back.
      await edit(tester, 'Long stage');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);
      // A value moved and moved back is no change either.
      await edit(tester, 'Long stage');
      await slide(tester, 'Duration', 40000);
      await slide(tester, 'Duration', 30000);
      await name(tester, ' Long  stage ');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);
    });

    testWidgets('with changes it asks, and Discard stores nothing',
        (tester) async {
      await pumpDrillsTab(tester);
      final before = prefs.getString('custom_drills');
      expect(before, contains('Bill Drill'));

      // A value alone is a change, also for a drill without a name yet.
      await openNew(tester);
      await pick(tester, 'Par');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);
      expect(chosen(tester, 'Par'), isTrue);

      // Back asks too, as does a name alone.
      await pick(tester, 'Standard');
      await name(tester, 'Half done');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsNothing);

      await edit(tester, 'Bill Drill');
      await slide(tester, 'Sensitivity', 60);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);

      expect(drills().map((d) => d.name),
          ['Bill Drill', 'Long stage', 'Free fire']);
      expect(drills().first.config, _par);
      expect(prefs.getString('custom_drills'), before);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('Edit on the Drills tab', () {
    testWidgets('the menu of a drill is Apply, Edit, Share, Delete',
        (tester) async {
      await pumpDrillsTab(tester);
      await openMenuOf(tester, 'Bill Drill');
      final items = tester
          .widgetList<PopupMenuItem<Object?>>(
              find.byWidgetPredicate((w) => w is PopupMenuItem))
          .map((item) => (item.child! as Text).data)
          .toList();
      expect(items, ['Apply', 'Edit', 'Share', 'Delete']);
    });

    testWidgets(
        'name and values are stored in one go, the drill keeps its place '
        'and its playlists, and the settings stay', (tester) async {
      await pumpDrillsTab(
        tester,
        // The settings hold Bill Drill: it is the active one.
        settings: const AppSettings(
          drillMode: DrillMode.par,
          parDurationMs: 2000,
        ),
        playlists: const [
          DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2, 1]),
        ],
      );
      final settingsBefore = storedSettings();
      expect(container.read(activeDrillProvider)?.name, 'Bill Drill');
      var writes = 0;
      container.listen(customDrillsProvider, (_, __) => writes++);

      await edit(tester, 'Bill Drill');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bill Drill');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(chosen(tester, 'Par'), isTrue);
      expect(readout('Duration', '2.0s'), findsOneWidget);
      // A drill may keep its name, however it is spelled; another drill's
      // name it may not take.
      expect(canSave(tester), isTrue);
      await name(tester, 'BILL drill');
      expect(canSave(tester), isTrue);
      await name(tester, 'long stage');
      expect(
          find.text('A drill with this name already exists'), findsOneWidget);
      expect(canSave(tester), isFalse);

      await name(tester, 'Bill Drill, slow');
      await slide(tester, 'Duration', 4000);
      await slide(tester, 'Repeat count', 2);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);
      expect(find.text('Updated “Bill Drill, slow”'), findsOneWidget);
      expect(writes, 1);
      expect(storedDrills().map((d) => (d.id, d.name)), [
        (1, 'Bill Drill, slow'),
        (2, 'Long stage'),
        (3, 'Free fire'),
      ]);
      expect(
        storedDrills().first.config,
        _par.copyWith(parDurationMs: 4000, parRepeatCount: 2),
      );
      expect(container.read(drillPlaylistsProvider).single.drillIds, [1, 2, 1]);
      // The settings were not touched, so the timer still runs the drill as
      // it was, and the edited drill is not the active one any more.
      expect(storedSettings(), settingsBefore);
      expect(settingsDrill(), _par);
      expect(container.read(activeDrillProvider), isNull);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });

    testWidgets('saved as it was, nothing is stored and nothing is said',
        (tester) async {
      await pumpDrillsTab(tester);
      var writes = 0;
      container.listen(customDrillsProvider, (_, __) => writes++);

      await edit(tester, 'Long stage');
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);
      expect(writes, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets(
        'Use current settings takes the values over, not the name, and '
        'only Save stores them', (tester) async {
      await pumpDrillsTab(tester, settings: _tuned);
      final settingsBefore = storedSettings();

      await edit(tester, 'Bill Drill');
      expect(tester.widget<TextButton>(useCurrent).onPressed, isNotNull);
      await name(tester, 'Bill Drill tuned');
      await tester.tap(useCurrent);
      await tester.pumpAndSettle();

      expect(readout('Fixed delay', '1.5s'), findsOneWidget);
      expect(readout('Duration', '3.5s'), findsOneWidget);
      expect(readout('Repeat count', '3 beeps'), findsOneWidget);
      expect(readout('Sensitivity', '33%'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bill Drill tuned');
      // Nothing left to take over, until a value moves away again.
      expect(tester.widget<TextButton>(useCurrent).onPressed, isNull);
      await slide(tester, 'Sensitivity', 34);
      expect(tester.widget<TextButton>(useCurrent).onPressed, isNotNull);
      await slide(tester, 'Sensitivity', 33);
      // Not stored yet.
      expect(storedDrills().first.config, _par);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Updated “Bill Drill tuned”'), findsOneWidget);
      expect(storedDrills().first.name, 'Bill Drill tuned');
      expect(storedDrills().first.config, DrillConfig.fromSettings(_tuned));
      expect(storedSettings(), settingsBefore);
      // The drill is now what the settings hold: the active one.
      expect(container.read(activeDrillProvider)?.id, 1);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('a drill that is what the settings hold has nothing to take',
        (tester) async {
      await pumpDrillsTab(tester);
      // The settings are the defaults, and so is Free fire.
      await edit(tester, 'Free fire');
      expect(tester.widget<TextButton>(useCurrent).onPressed, isNull);
    });
  });

  group('an edit that makes it a Standard drill (#131)', () {
    // Bill Drill is in two of them, in one of these twice.
    const inTwo = [
      DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [1, 2, 1]),
      DrillPlaylist(id: 2, name: 'Match day', drillIds: [2]),
      DrillPlaylist(id: 3, name: 'Dry fire', drillIds: [1]),
    ];
    final question = find.text('Save as a Standard drill?');
    final keep = find.widgetWithText(TextButton, 'Keep editing');
    final saveAnyway = find.widgetWithText(FilledButton, 'Save');

    Future<void> tapSave(WidgetTester tester) async {
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    void expectStored(String name, DrillConfig config) {
      final drill = storedDrills().firstWhere((d) => d.id == 1);
      expect((drill.name, drill.config), (name, config));
    }

    testWidgets(
        'asks at Save with the number of playlists; Keep editing goes back '
        'to the draft, Save stores it', (tester) async {
      await pumpDrillsTab(tester, playlists: inTwo);
      await edit(tester, 'Bill Drill');
      await name(tester, 'Bill Drill, free');
      await pick(tester, 'Standard');
      await slide(tester, 'Sensitivity', 60);
      await tapSave(tester);

      expect(question, findsOneWidget);
      expect(
        find.text('Playlists with this drill: 2. They will skip it, because a '
            'Standard drill has no last beep to end on.'),
        findsOneWidget,
      );
      await tester.tap(keep);
      await tester.pumpAndSettle();
      // The editor is still there, with everything as it was.
      expect(question, findsNothing);
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bill Drill, free');
      expect(chosen(tester, 'Standard'), isTrue);
      expect(readout('Sensitivity', '60%'), findsOneWidget);
      expectStored('Bill Drill', _par);
      expect(find.byType(SnackBar), findsNothing);

      // Asked anew at the next Save.
      await tapSave(tester);
      expect(question, findsOneWidget);
      await tester.tap(saveAnyway);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsNothing);
      expect(find.text('Updated “Bill Drill, free”'), findsOneWidget);
      expectStored(
        'Bill Drill, free',
        _par.copyWith(drillMode: DrillMode.standard, sensitivityPercent: 60),
      );
      // The playlists keep it, and skip it.
      expect(
        [for (final p in container.read(drillPlaylistsProvider)) p.drillIds],
        [
          [1, 2, 1],
          [2],
          [1],
        ],
      );
    });

    testWidgets('Back and a tap beside the question keep editing',
        (tester) async {
      await pumpDrillsTab(tester, playlists: inTwo);
      await edit(tester, 'Bill Drill');
      await pick(tester, 'Standard');
      for (final leave in [
        () => tester.binding.handlePopRoute(),
        () => tester.tapAt(const Offset(200, 20)),
      ]) {
        await tapSave(tester);
        expect(question, findsOneWidget);
        await leave();
        await tester.pumpAndSettle();
        expect(question, findsNothing);
        expect(find.widgetWithText(AppBar, 'Edit drill'), findsOneWidget);
        expect(chosen(tester, 'Standard'), isTrue);
        expectStored('Bill Drill', _par);
      }
    });

    testWidgets('asks as well when Use current settings made it one',
        (tester) async {
      // The settings are the defaults: a Standard drill.
      await pumpDrillsTab(tester, playlists: inTwo);
      await edit(tester, 'Long stage');
      await tester.tap(useCurrent);
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(question, findsOneWidget);
      expect(
          find.textContaining('Playlists with this drill: 2.'), findsOneWidget);
    });

    testWidgets('counts a playlist that was added while the editor was open',
        (tester) async {
      await pumpDrillsTab(tester);
      await edit(tester, 'Bill Drill');
      await pick(tester, 'Standard');
      // A playlist someone shared, with a drill that is saved here already.
      await container.read(drillPlaylistsProvider.notifier).addFilled(
            name: 'Shared',
            notes: '',
            drillIds: [1],
            autoPlay: true,
            breakSeconds: 10,
          );
      await tapSave(tester);
      expect(
          find.textContaining('Playlists with this drill: 1.'), findsOneWidget);
    });

    testWidgets('a name taken while it asks is turned down after the answer',
        (tester) async {
      await pumpDrillsTab(tester, playlists: inTwo);
      await edit(tester, 'Bill Drill');
      await name(tester, 'Fresh');
      await pick(tester, 'Standard');
      await tapSave(tester);
      await container
          .read(customDrillsProvider.notifier)
          .addAll([(name: 'Fresh', config: _stage)]);
      await tester.tap(saveAnyway);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Edit drill'), findsOneWidget);
      expect(
          find.text('A drill with this name already exists'), findsOneWidget);
      expectStored('Bill Drill', _par);
    });

    testWidgets('does not ask when no playlist has the drill', (tester) async {
      await pumpDrillsTab(
        tester,
        playlists: const [
          DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [2]),
        ],
      );
      await edit(tester, 'Bill Drill');
      await pick(tester, 'Standard');
      await tapSave(tester);
      expect(question, findsNothing);
      expect(find.text('Updated “Bill Drill”'), findsOneWidget);
      expectStored('Bill Drill', _par.copyWith(drillMode: DrillMode.standard));
    });

    testWidgets('does not ask when the playlists skipped it before',
        (tester) async {
      await pumpDrillsTab(
        tester,
        saved: [CustomDrill(id: 1, name: 'Free fire', config: _standard)],
        playlists: inTwo,
      );
      await edit(tester, 'Free fire');
      await slide(tester, 'Sensitivity', 60);
      await tapSave(tester);
      expect(question, findsNothing);
      expectStored('Free fire', _standard.copyWith(sensitivityPercent: 60));

      // Nor when it becomes one they run.
      await edit(tester, 'Free fire');
      await pick(tester, 'Stage');
      await tapSave(tester);
      expect(question, findsNothing);
      expect(storedDrills().single.config.drillMode, DrillMode.stage);
    });

    testWidgets('does not ask about an edit after which the playlists run it',
        (tester) async {
      await pumpDrillsTab(tester, playlists: inTwo);
      await edit(tester, 'Bill Drill');
      await name(tester, 'Bill Drill, long');
      await pick(tester, 'Stage');
      await tapSave(tester);
      expect(question, findsNothing);
      expect(find.text('Updated “Bill Drill, long”'), findsOneWidget);
      expectStored(
          'Bill Drill, long', _par.copyWith(drillMode: DrillMode.stage));
    });
  });

  group('New drill in a playlist', () {
    Future<void> openSheet(WidgetTester tester, String playlist) async {
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(playlist));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add drill'));
      await tester.pumpAndSettle();
    }

    final newRow = find.widgetWithText(ListTile, 'New drill');

    testWidgets(
        'the row above the drills makes a drill, adds it to the playlist '
        'and comes back to the sheet', (tester) async {
      await pumpDrillsTab(
        tester,
        playlists: const [
          DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [2]),
        ],
      );
      final settingsBefore = storedSettings();
      await openSheet(tester, 'Warm-up');

      expect(newRow, findsOneWidget);
      expect(
        tester.getTopLeft(newRow).dy,
        lessThan(tester.getTopLeft(find.text('Bill Drill')).dy),
      );
      await tester.tap(newRow);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsOneWidget);

      // The settings hold a Standard drill, which no playlist takes: the
      // new drill starts as a Par drill, and Standard can't be picked.
      expect(settingsDrill().drillMode, DrillMode.standard);
      expect(chosen(tester, 'Par'), isTrue);
      expect(readout('Duration', '2.0s'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(chip('Standard')).onSelected, isNull);
      expect(find.textContaining('Standard drills have no last beep'),
          findsOneWidget);
      await tester.tap(chip('Standard'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(chosen(tester, 'Par'), isTrue);
      // Stage is as good as Par.
      await pick(tester, 'Stage');
      expect(chosen(tester, 'Stage'), isTrue);
      await pick(tester, 'Par');

      await name(tester, 'Reload');
      await slide(tester, 'Duration', 3000);
      await tester.tap(save);
      await tester.pumpAndSettle();

      // Back on the sheet, which shows the drill as added, once.
      expect(find.widgetWithText(AppBar, 'New drill'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Done'), findsOneWidget);
      final added = find.ancestor(
        of: find.text('Reload'),
        matching: find.widgetWithIcon(ListTile, Icons.add_circle_outline),
      );
      expect(find.descendant(of: added, matching: find.text('1×')),
          findsOneWidget);
      // The sheet says it; a snack bar would lie behind it.
      expect(find.byType(SnackBar), findsNothing);

      expect(storedDrills().last.name, 'Reload');
      expect(storedDrills().last.config,
          _standard.copyWith(drillMode: DrillMode.par, parDurationMs: 3000));
      expect(
        SettingsService(prefs).loadPlaylists().single.drillIds,
        [2, storedDrills().last.id],
      );
      expect(storedSettings(), settingsBefore);

      // The sheet goes on as before.
      await tester.tap(find.text('Bill Drill'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(container.read(drillPlaylistsProvider).single.drillIds, [2, 4, 1]);
    });

    testWidgets('the sheet moves to the new drill where the list is long',
        (tester) async {
      await pumpDrillsTab(
        tester,
        saved: [
          for (var i = 1; i <= 12; i++)
            CustomDrill(id: i, name: 'Drill $i', config: _par),
        ],
        playlists: const [DrillPlaylist(id: 1, name: 'Warm-up')],
      );
      // A screen on which the sheet shows only the first of the drills.
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      await openSheet(tester, 'Warm-up');
      expect(find.text('Drill 1'), findsOneWidget);
      expect(find.text('Drill 12'), findsNothing);

      await tester.tap(newRow);
      await tester.pumpAndSettle();
      await name(tester, 'Reload');
      await tester.tap(save);
      // The page closes, the drill is stored and added, and then the list
      // moves: each of them in frames of its own.
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      // The new drill is saved after the last one. The list has moved there,
      // and the row says that the playlist has it.
      final added = find.ancestor(
        of: find.text('Reload'),
        matching: find.widgetWithIcon(ListTile, Icons.add_circle_outline),
      );
      expect(added, findsOneWidget);
      expect(find.descendant(of: added, matching: find.text('1×')),
          findsOneWidget);
      expect(
        tester.getRect(added).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.widgetWithText(FilledButton, 'Done')).top,
        ),
      );
      expect(find.text('Drill 1'), findsNothing);
    });

    testWidgets('settings that hold a Par or Stage drill start it as they are',
        (tester) async {
      await pumpDrillsTab(
        tester,
        settings: const AppSettings(
          drillMode: DrillMode.stage,
          stageDurationMs: 45000,
        ),
        playlists: const [DrillPlaylist(id: 1, name: 'Warm-up')],
      );
      await openSheet(tester, 'Warm-up');
      await tester.tap(newRow);
      await tester.pumpAndSettle();
      expect(chosen(tester, 'Stage'), isTrue);
      expect(readout('Duration', '45s'), findsOneWidget);
    });

    testWidgets('closed without saving, the playlist is as it was',
        (tester) async {
      await pumpDrillsTab(
        tester,
        playlists: const [
          DrillPlaylist(id: 1, name: 'Warm-up', drillIds: [2]),
        ],
      );
      await openSheet(tester, 'Warm-up');
      await tester.tap(newRow);
      await tester.pumpAndSettle();
      await name(tester, 'Never');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Done'), findsOneWidget);
      expect(drills(), hasLength(3));
      expect(container.read(drillPlaylistsProvider).single.drillIds, [2]);
    });

    testWidgets('with no drill a playlist takes, the sheet points to the row',
        (tester) async {
      await pumpDrillsTab(
        tester,
        saved: [CustomDrill(id: 1, name: 'Free fire', config: _standard)],
        playlists: const [DrillPlaylist(id: 1, name: 'Warm-up')],
      );
      await openSheet(tester, 'Warm-up');
      expect(
        find.text(
            'No Par or Stage drill saved yet. Tap New drill to create one.'),
        findsOneWidget,
      );
      expect(tester.widget<ListTile>(newRow).enabled, isTrue);
    });

    testWidgets('a full playlist takes no new drill either', (tester) async {
      await pumpDrillsTab(
        tester,
        playlists: [
          DrillPlaylist(
            id: 1,
            name: 'Long day',
            drillIds: List.filled(DrillPlaylist.maxDrills - 1, 2),
          ),
        ],
      );
      await openSheet(tester, 'Long day');
      expect(tester.widget<ListTile>(newRow).enabled, isTrue);

      // The last place goes to a saved drill.
      await tester.tap(find.widgetWithText(ListTile, 'Bill Drill'));
      await tester.pumpAndSettle();
      expect(container.read(drillPlaylistsProvider).single.isFull, isTrue);
      expect(tester.widget<ListTile>(newRow).enabled, isFalse);
      await tester.tap(newRow, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'New drill'), findsNothing);
    });
  });
}
