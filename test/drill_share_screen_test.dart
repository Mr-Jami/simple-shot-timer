// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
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
import 'package:simple_shot_timer/models/drill_code.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_import.dart';
import 'package:simple_shot_timer/models/drill_link.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/app_busy_provider.dart';
import 'package:simple_shot_timer/providers/custom_drills_provider.dart';
import 'package:simple_shot_timer/providers/drill_import_provider.dart';
import 'package:simple_shot_timer/providers/drill_inbox_provider.dart';
import 'package:simple_shot_timer/providers/drill_playlists_provider.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/providers/timer_provider.dart';
import 'package:simple_shot_timer/providers/video_providers.dart';
import 'package:simple_shot_timer/screens/custom_drills_screen.dart';
import 'package:simple_shot_timer/screens/drill_import_host.dart';
import 'package:simple_shot_timer/screens/main_shell.dart';
import 'package:simple_shot_timer/screens/video_import_screen.dart';
import 'package:simple_shot_timer/services/incoming_links.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/services/video/clip_picker.dart';
import 'package:simple_shot_timer/services/video/video_work_dir.dart';
import 'package:simple_shot_timer/utils/cancel_token.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/qr_code_view.dart';

import 'timer_harness.dart';

/// Sharing a drill or a playlist and taking one in (issue #92), through the
/// Drills tab and the preview that shows over the app.

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

/// The links the system hands the app, fed by the test.
class _Links implements IncomingLinks {
  final controller = StreamController<String>.broadcast();

  /// The link the app is started with, if any.
  String? initial;

  @override
  String? takeInitial() {
    final link = initial;
    initial = null;
    return link;
  }

  @override
  Stream<String> get links => controller.stream;
}

/// An importer whose storage refuses the write.
class _FailingImporter extends DrillImporter {
  _FailingImporter(super.ref);

  @override
  Future<ImportPlan> save(SharedItem item) async =>
      throw const FileSystemException('disk full');
}

/// No real files: a session that only stands for its folder.
class _NoFilesSession extends VideoSession {
  _NoFilesSession() : super(Directory('session'));

  @override
  Future<String> adopt(String pickedPath) async => pickedPath;

  @override
  Future<void> deletePcm() async {}

  @override
  Future<void> dispose() async {}
}

class _NoFilesWorkDir extends VideoWorkDir {
  @override
  Future<VideoSession> createSession() async => _NoFilesSession();
}

/// The system's picker, open until the test closes it.
class _OpenPicker implements ClipPicker {
  Completer<String?>? _pick;

  bool get isOpen => _pick != null && !_pick!.isCompleted;

  /// The picker went away with nothing chosen.
  void close() => _pick!.complete(null);

  @override
  Future<String?> pick(
    ClipSource source,
    VideoSession session, {
    void Function(double fraction)? onCopyProgress,
    CancelToken? cancel,
  }) =>
      (_pick = Completer<String?>()).future;
}

final _par = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.instant,
  parDurationMs: 2000,
  sensitivityPercent: 40,
));
final _stage = DrillConfig.fromSettings(const AppSettings(
  drillMode: DrillMode.stage,
  stageDurationMs: 30000,
));

String _link(SharedItem item) => DrillLink.forCode(DrillCode.encode(item)!);

final _elPrez = SharedDrill(name: 'El Presidente', config: _stage);

void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  /// What the app put on the clipboard, and what Paste gives back.
  String? clipboard;
  final shared = <({String text, String? subject})>[];
  final imported = <ImportPlan>[];
  var failures = 0;
  late _Links links;

  setUp(() {
    clipboard = null;
    shared.clear();
    imported.clear();
    failures = 0;
    links = _Links();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboard = (call.arguments as Map)['text'] as String?;
          return null;
        case 'Clipboard.getData':
          return clipboard == null ? null : {'text': clipboard};
      }
      return null;
    });
  });

  /// Pumps [home] over two saved drills and the playlist "Routine", with
  /// the sensitivity in use at 15 %.
  Future<TimerHarness> pump(
    WidgetTester tester, {
    required Widget home,
    String waitFor = 'Saved drills',
    List<Override> overrides = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1100);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = SettingsService(prefs);
    await service.save(const AppSettings(
      sensitivityPercent: 15,
      delayMode: DelayMode.instant,
    ));
    await service.saveDrills([
      CustomDrill(id: 1, name: 'Bill Drill', config: _par),
      CustomDrill(
        id: 2,
        name: 'Free fire',
        config: DrillConfig.fromSettings(const AppSettings()),
      ),
    ]);
    await service.savePlaylists([
      const DrillPlaylist(id: 1, name: 'Routine', drillIds: [1, 2, 1]),
      const DrillPlaylist(id: 2, name: 'Nothing to run', drillIds: [2]),
    ]);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
      incomingLinksProvider.overrideWithValue(links),
      shareTextProvider.overrideWithValue((text, {subject, origin}) async {
        shared.add((text: text, subject: subject));
      }),
      ...overrides,
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text(waitFor).evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    return h;
  }

  /// The Drills tab with the host that shows what comes in.
  Future<TimerHarness> pumpDrillsTab(WidgetTester tester) => pump(
        tester,
        home: DrillImportHost(
          onSaved: imported.add,
          onFailed: () => failures++,
          child: const Scaffold(body: CustomDrillsScreen()),
        ),
      );

  Finder rowOf(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ListTile));

  List<String> drillNames(TimerHarness h) =>
      [for (final d in h.container.read(customDrillsProvider)) d.name];

  group('sharing', () {
    testWidgets('a drill goes out from its menu as a QR code and a link',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      final link = _link(SharedDrill(name: 'Bill Drill', config: _par));

      await tester.tap(find.descendant(
        of: rowOf('Bill Drill'),
        matching: find.byIcon(Icons.more_vert),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(find.text('Share drill'), findsOneWidget);
      expect(tester.widget<QrCodeView>(find.byType(QrCodeView)).data, link);
      // What the drill runs, without the sender's sensitivity (40 %): not
      // on the sheet, and not in the link.
      expect(find.text('Par mode · Instant start · Par 2.0s'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining('40%'),
        ),
        findsNothing,
      );
      expect(
          link,
          'https://simpleshottimer.com/d#1.P2000.I.Bill_Drill.'
          '${link.substring(link.length - 4)}');

      // Nothing has left the app yet.
      expect(shared, isEmpty);
      expect(clipboard, isNull);

      await tester.tap(find.text('Share link'));
      await tester.pump();
      expect(shared, [(text: link, subject: 'Bill Drill')]);

      await tester.tap(find.text('Copy link'));
      await tester.pump();
      expect(clipboard, link);
      expect(find.text('Copied'), findsOneWidget);

      // Sharing changes nothing that is saved.
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
    });

    testWidgets('a playlist goes out from its page with the drills it runs',
        (tester) async {
      await pumpDrillsTab(tester);
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(find.text('Share playlist'), findsOneWidget);
      // Two of its three entries run (the Standard drill is skipped): two
      // drills of 2 s and one break of 10 s.
      expect(
        find.text('2 drills · Auto-play, 10s break · About 0:14 min'),
        findsOneWidget,
      );
      await tester.tap(find.text('Share link'));
      await tester.pump();
      final code = DrillLink.codeOf(shared.single.text)!;
      final item =
          (DrillCode.decode(code, sensitivityPercent: 15) as DrillCodeValid)
              .item as SharedPlaylist;
      expect(item.name, 'Routine');
      expect(
          [for (final d in item.drills) d.name], ['Bill Drill', 'Bill Drill']);
    });

    testWidgets(
        'a playlist with notes shows them before they go out, and says '
        'that the link holds them (#108)', (tester) async {
      final h = await pumpDrillsTab(tester);
      // Typed with a gap that sharing takes out.
      await h.container
          .read(drillPlaylistsProvider.notifier)
          .setNotes(1, 'Two  targets at 7 m.\n\n\nDraw, two each.');
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      expect(find.text('Share playlist'), findsOneWidget);
      // As the receiver gets them, under their label.
      expect(
        find.descendant(of: sheet, matching: find.text('Notes')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Two targets at 7 m.\n\nDraw, two each.'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('It holds the name, the notes and the times'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Share link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share link'));
      await tester.pump();
      final code = DrillLink.codeOf(shared.single.text)!;
      expect(code, startsWith('2.L.'));
      final item =
          (DrillCode.decode(code, sensitivityPercent: 15) as DrillCodeValid)
              .item as SharedPlaylist;
      expect(item.notes, 'Two targets at 7 m.\n\nDraw, two each.');
      // The playlist keeps what was typed.
      expect(
        h.container.read(drillPlaylistsProvider).first.notes,
        'Two  targets at 7 m.\n\n\nDraw, two each.',
      );
    });

    testWidgets(
        'a playlist without notes says nothing of notes, and its link '
        'is one the app before them reads', (tester) async {
      await pumpDrillsTab(tester);
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Notes'),
        ),
        findsNothing,
      );
      expect(
        find.textContaining('It holds the name and the times, nothing else'),
        findsOneWidget,
      );
      await tester.tap(find.text('Share link'));
      await tester.pump();
      expect(DrillLink.codeOf(shared.single.text), startsWith('1.L.'));
    });

    testWidgets('a playlist with nothing to run says so and shares nothing',
        (tester) async {
      await pumpDrillsTab(tester);
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nothing to run'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(find.text('Share playlist'), findsNothing);
      expect(find.textContaining('Add a Par or Stage drill'), findsOneWidget);
      expect(shared, isEmpty);
    });
  });

  group('importing', () {
    testWidgets('by pasting: the preview saves nothing until Add is tapped',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      clipboard = 'Try this: ${_link(_elPrez)}';

      await tester.tap(find.byTooltip('Import from a link'));
      await tester.pumpAndSettle();
      // The clipboard is not read by opening the dialog.
      expect(find.textContaining('simpleshottimer.com'), findsNothing);

      // Not a code: said under the field, and there is no going on.
      await tester.enterText(find.byType(TextField), 'https://example.com/x');
      await tester.pump();
      expect(find.textContaining('not a drill link or code'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsNothing);

      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not a drill link or code'), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // The preview: the heading is the app's, the name stands in its field.
      expect(find.text('Shared drill'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
      expect(find.text('El Presidente'), findsOneWidget);
      expect(
          find.text('Stage mode · Random delay · Stage 30s'), findsOneWidget);
      expect(find.textContaining('your own sensitivity (15%)'), findsOneWidget);
      // Nothing is saved by looking.
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      expect(imported, isEmpty);

      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsNothing);
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'El Presidente']);
      final added = h.container.read(customDrillsProvider).last;
      expect(added.config.stageDurationMs, 30000);
      expect(added.config.sensitivityPercent, 15);
      expect(imported.single.name, 'El Presidente');
      expect(h.container.read(drillInboxProvider), isNull);
      // The timer's own setup is what it was: nothing was applied.
      expect(h.container.read(settingsProvider).drillMode, DrillMode.standard);
    });

    testWidgets('the preview never says "already" about what it is adding',
        (tester) async {
      // Issue #160: it slid away with "You already have this drill."
      final h = await pumpDrillsTab(tester);
      final list = SharedPlaylist(
        name: 'Match day',
        autoPlay: false,
        breakSeconds: 10,
        drills: [_elPrez],
      );
      for (final (item, add) in <(SharedItem, String)>[
        (_elPrez, 'Add to my drills'),
        (list, 'Add to my playlists'),
      ]) {
        links.controller.add(_link(item));
        await tester.pumpAndSettle();
        await tester.tap(find.text(add));
        for (var ms = 0; ms < 500; ms += 16) {
          expect(find.textContaining('You already have'), findsNothing,
              reason: '$add, $ms ms after it');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(find.text(add), findsNothing);
      }
      expect(imported, hasLength(2));
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'El Presidente']);

      // Opened once more, it does say so.
      links.controller.add(_link(list));
      await tester.pumpAndSettle();
      expect(find.textContaining('You already have'), findsOneWidget);
    });

    testWidgets('a link that comes in as the preview closes gets its own',
        (tester) async {
      await pumpDrillsTab(tester);
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to my drills'));
      await tester.pump(const Duration(milliseconds: 40));
      final other = SharedDrill(name: 'Accelerator', config: _par);
      links.controller.add(_link(other));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 40));
      expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('El Presidente'),
          ),
          findsOneWidget,
          reason: 'what is being added');
      await tester.pumpAndSettle();
      expect(find.text('Accelerator'), findsOneWidget);
      expect(find.text('Add to my drills'), findsOneWidget);
      expect(imported.single.name, 'El Presidente');
    });

    testWidgets('a drag down on the drills of a playlist turns it down',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller.add(_link(SharedPlaylist(
        name: 'Match day',
        autoPlay: false,
        breakSeconds: 10,
        drills: [_elPrez, SharedDrill(name: 'Accelerator', config: _par)],
      )));
      await tester.pumpAndSettle();
      await tester.fling(find.text('Accelerator'), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(h.container.read(drillInboxProvider), isNull);
      expect(imported, isEmpty);
    });

    testWidgets('turned down, nothing is saved', (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsNothing);
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      expect(h.container.read(drillInboxProvider), isNull);
      expect(imported, isEmpty);

      // The same link again is shown again.
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsOneWidget);
    });

    testWidgets('a drill that is saved already is reported, not added twice',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      // The saved drill as its owner would share it.
      links.controller.add(_link(SharedDrill.of(
        h.container.read(customDrillsProvider).first,
      )));
      await tester.pumpAndSettle();

      expect(find.text('Shared drill'), findsOneWidget);
      expect(find.text('You already have this drill.'), findsOneWidget);
      expect(find.text('Add to my drills'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      expect(imported, isEmpty);
    });

    testWidgets(
        'a name that is taken by another drill gets a number, and '
        'the preview says so', (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller
          .add(_link(SharedDrill(name: 'Bill Drill', config: _stage)));
      await tester.pumpAndSettle();

      expect(
        find.text('You already have a different drill called “Bill Drill”. '
            'This one will be saved as “Bill Drill (2)”.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'Bill Drill (2)']);
      // The drill that had the name is what it was.
      expect(h.container.read(customDrillsProvider).first.config, _par);
    });

    testWidgets(
        'a playlist shows every drill, how it moves on and how long '
        'it takes', (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller.add(_link(SharedPlaylist(
        name: 'Match day',
        autoPlay: true,
        breakSeconds: 30,
        drills: [
          SharedDrill(name: 'Bill Drill', config: _par),
          _elPrez,
          SharedDrill(name: 'Bill Drill', config: _par),
        ],
      )));
      await tester.pumpAndSettle();

      expect(find.text('Shared playlist'), findsOneWidget);
      expect(find.text('Match day'), findsOneWidget);
      // 2 s + (2.5 s + 30 s) + 2 s, and two breaks of 30 s.
      expect(
        find.text('3 drills · Auto-play, 30s break · About 1:36 min'),
        findsOneWidget,
      );
      expect(find.text('Bill Drill'), findsNWidgets(3)); // one in the tab
      expect(find.text('El Presidente'), findsOneWidget);
      expect(h.container.read(drillPlaylistsProvider), hasLength(2));

      await tester.tap(find.text('Add to my playlists'));
      await tester.pumpAndSettle();
      // The drill that was there is used; the new one is added once.
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'El Presidente']);
      final added = h.container.read(drillPlaylistsProvider).last;
      expect(added.name, 'Match day');
      expect(added.drillIds, [1, 3, 1]);
      expect(added.breakSeconds, 30);
      expect(imported.single, isA<PlaylistImportPlan>());
      // Nothing started playing.
      expect(h.phase, TimerPhase.idle);
    });

    testWidgets(
        'a playlist that comes with notes shows them under their label, '
        'and they are saved with it (#108)', (tester) async {
      final h = await pumpDrillsTab(tester);
      const notes = 'Two targets at 7 m.\n\nTAP OK TO UPDATE';
      links.controller.add(_link(SharedPlaylist(
        name: 'Match day',
        notes: notes,
        autoPlay: true,
        breakSeconds: 30,
        drills: [SharedDrill(name: 'Bill Drill', config: _par), _elPrez],
      )));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      expect(find.text('Shared playlist'), findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Notes')),
        findsOneWidget,
      );
      // A stranger's words: text in a field, and on no button.
      expect(find.descendant(of: sheet, matching: find.text(notes)),
          findsOneWidget);
      expect(
        find.ancestor(
          of: find.text(notes),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
        findsNothing,
      );
      expect(find.text('El Presidente'), findsOneWidget);

      await tester.tap(find.text('Add to my playlists'));
      await tester.pumpAndSettle();
      final added = h.container.read(drillPlaylistsProvider).last;
      expect(added.name, 'Match day');
      expect(added.notes, notes);
      expect((imported.single as PlaylistImportPlan).notes, notes);

      // The same link again: it is there already, notes and all.
      links.controller.add(_link(SharedPlaylist(
        name: 'Match day',
        notes: notes,
        autoPlay: true,
        breakSeconds: 30,
        drills: [SharedDrill(name: 'Bill Drill', config: _par), _elPrez],
      )));
      await tester.pumpAndSettle();
      expect(find.text('You already have this playlist.'), findsOneWidget);
    });

    testWidgets('a link that is no drill, or a newer app\'s, says what it is',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller.add('https://simpleshottimer.com/d#1.S.I.Cut_of');
      await tester.pumpAndSettle();
      expect(find.text('This link doesn\'t work'), findsOneWidget);
      expect(find.text('Add to my drills'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      links.controller.add('https://simpleshottimer.com/d#3.S.I.Future');
      await tester.pumpAndSettle();
      expect(find.text('Update the app first'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Any other address shows nothing at all.
      links.controller.add('https://evil.example/d#${_link(_elPrez)}');
      links.controller.add('https://simpleshottimer.com/privacy/');
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
    });

    testWidgets('a newer link takes the place of the one on screen',
        (tester) async {
      final h = await pumpDrillsTab(tester);
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      expect(find.text('El Presidente'), findsOneWidget);

      links.controller.add(_link(SharedDrill(name: 'Dot drill', config: _par)));
      await tester.pumpAndSettle();
      // One sheet, with the newer drill in it.
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('El Presidente'), findsNothing);
      expect(find.text('Dot drill'), findsOneWidget);

      // A tap that was on its way to the old drill adds nothing: for a
      // moment after the change the button is off.
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      expect(find.byType(BottomSheet), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 800));
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'Dot drill']);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('in the app', () {
    /// Taps a button and lets the run it starts or stops settle.
    Future<void> tap(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets(
        'a link that arrives during a string waits for its end, '
        'and the string runs on', (tester) async {
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      await tap(tester, find.text('START'));
      expect(h.phase, TimerPhase.running);

      links.controller.add(_link(_elPrez));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Nothing shows, not even a notice (it would sit on STOP), and the
      // string is untouched.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Shared drill'), findsNothing);
      expect(h.phase, TimerPhase.running);
      expect(h.source.stopCalls, 0);
      expect(h.container.read(drillInboxProvider), isNotNull);

      await tester.pump(const Duration(seconds: 20));
      expect(find.text('Shared drill'), findsNothing);
      expect(h.phase, TimerPhase.running);

      await tap(tester, find.text('STOP'));
      await tester.pumpAndSettle();
      expect(h.phase, TimerPhase.finished);
      expect(find.text('Shared drill'), findsOneWidget);
      expect(find.text('El Presidente'), findsOneWidget);
      expect(drillNames(h), ['Bill Drill', 'Free fire']);

      // Saved. The result of the string stays on screen: the Timer tab is
      // not left for the Drills tab while it shows one.
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();
      expect(drillNames(h), ['Bill Drill', 'Free fire', 'El Presidente']);
      expect(find.text('Added “El Presidente” to your drills'), findsOneWidget);
      expect(h.phase, TimerPhase.finished);
      expect(find.text('Saved drills').hitTestable(), findsNothing);
    });

    testWidgets('a link the app was started with shows on its first screen',
        (tester) async {
      links.initial = _link(_elPrez);
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      await tester.pumpAndSettle();

      expect(find.text('Shared drill'), findsOneWidget);
      expect(find.text('El Presidente'), findsOneWidget);
      // Shown, and no more than that.
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      expect(h.phase, TimerPhase.idle);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsNothing);
      expect(h.container.read(drillInboxProvider), isNull);
    });

    testWidgets('a link that arrives during a video export waits for its end',
        (tester) async {
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      final exports = h.container.read(exportActivityProvider);
      final export = Object();
      exports.began(export);
      await tester.pump();

      links.controller.add(_link(_elPrez));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Shared drill'), findsNothing);
      expect(h.container.read(drillInboxProvider), isNotNull);

      exports.ended(export);
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsOneWidget);
      expect(find.text('El Presidente'), findsOneWidget);
    });

    testWidgets(
        'a link that arrives between two drills of a playlist waits for the '
        'playlist to end', (tester) async {
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      final player = h.container.read(playlistPlayerProvider.notifier);
      // Auto-play: after a drill a break counts down to the next one.
      expect(
        player.play(const DrillPlaylist(
          id: 1,
          name: 'Routine',
          drillIds: [1, 2, 1],
          autoPlay: true,
          breakSeconds: 30,
        )),
        isTrue,
      );
      await tester.pump();
      await tap(tester, find.text('START'));
      // Bill Drill ends by itself after its one par beep at 2 s.
      await tester.pump(const Duration(
        milliseconds: 2000 + TimerNotifier.endTailMs,
      ));
      await tester.pump();
      expect(h.container.read(playlistPlayerProvider)!.onBreak, isTrue);
      // No string runs in the break: only the playlist holds the link back.
      expect(h.container.read(timerProvider).inProgress, isFalse);

      links.controller.add(_link(_elPrez));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Shared drill'), findsNothing);
      expect(h.container.read(playlistPlayerProvider)!.onBreak, isTrue);

      await tester.tap(find.byTooltip('End playlist'));
      await tester.pumpAndSettle();
      expect(h.container.read(playlistPlayerProvider), isNull);
      expect(find.text('Shared drill'), findsOneWidget);
    });

    testWidgets(
        'a link that closes the open file picker shows over the Video tab, '
        'not over an empty page', (tester) async {
      final picker = _OpenPicker();
      final h = await pump(
        tester,
        home: const MainShell(),
        waitFor: 'START',
        overrides: [
          videoWorkDirProvider.overrideWithValue(_NoFilesWorkDir()),
          clipPickerProvider.overrideWithValue(picker),
        ],
      );
      final bar = find.byType(AppNavigationBar);
      await tester.tap(find.descendant(of: bar, matching: find.text('Video')));
      await tester.pumpAndSettle();
      final chooseFiles = find.text('or choose from Files');
      await tester.tap(chooseFiles);
      await tester.pumpAndSettle();
      expect(find.byType(VideoImportScreen), findsOneWidget);
      expect(picker.isOpen, isTrue);

      // Android closes the picker for the link, and the pick ends as
      // cancelled when the preview is up already.
      links.controller.add(_link(_elPrez));
      await tester.pump();
      picker.close();
      await tester.pumpAndSettle();

      // The import screen took itself away, not the preview.
      expect(find.byType(VideoImportScreen), findsNothing);
      expect(find.text('Shared drill'), findsOneWidget);
      expect(h.container.read(drillInboxProvider), isNotNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Shared drill'), findsNothing);
      expect(h.container.read(drillInboxProvider), isNull);
      // Back on the Video tab, with its buttons and the tab bar in reach.
      expect(chooseFiles.hitTestable(), findsOneWidget);
      expect(bar.hitTestable(), findsOneWidget);
    });

    testWidgets('an import that could not be saved says so', (tester) async {
      final h = await pump(
        tester,
        home: const MainShell(),
        waitFor: 'START',
        overrides: [drillImporterProvider.overrideWith(_FailingImporter.new)],
      );
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();

      expect(
        find.text("It couldn't be saved. Please try again."),
        findsOneWidget,
      );
      expect(find.textContaining('Added'), findsNothing);
      expect(drillNames(h), ['Bill Drill', 'Free fire']);
      // Not taken to the Drills tab as after a save.
      expect(find.text('Saved drills').hitTestable(), findsNothing);
    });

    testWidgets('a saved drill is shown where it went, on the Drills tab',
        (tester) async {
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      // On the Playlists side, to see the tab turn to the drills.
      h.container.read(drillsSectionProvider.notifier).state =
          DrillsSection.playlists;
      links.controller.add(_link(_elPrez));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to my drills'));
      await tester.pumpAndSettle();

      expect(find.text('Added “El Presidente” to your drills'), findsOneWidget);
      expect(find.text('Saved drills').hitTestable(), findsOneWidget);
      expect(find.text('El Presidente').hitTestable(), findsOneWidget);
    });

    testWidgets('a saved playlist is shown on the Playlists side',
        (tester) async {
      final h = await pump(tester, home: const MainShell(), waitFor: 'START');
      links.controller.add(_link(SharedPlaylist(
        name: 'Match day',
        autoPlay: false,
        breakSeconds: 10,
        drills: [_elPrez],
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to my playlists'));
      await tester.pumpAndSettle();

      expect(h.container.read(drillPlaylistsProvider).last.name, 'Match day');
      expect(find.text('Match day').hitTestable(), findsOneWidget);
      expect(h.container.read(drillsSectionProvider), DrillsSection.playlists);
      // Saving started nothing.
      expect(h.phase, TimerPhase.idle);
    });
  });

  group('the QR code', () {
    test('holds the longest link there is, and says when a text is too long',
        () {
      final longest = DrillLink.forCode('A' * DrillCode.maxLength);
      expect(QrCodeView.imageOf(longest), isNotNull);
      expect(QrCodeView.imageOf(_link(_elPrez))!.moduleCount, lessThan(45));
      expect(QrCodeView.imageOf('A' * 5000), isNull);
    });
  });
}
