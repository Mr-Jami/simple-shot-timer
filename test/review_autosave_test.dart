// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/string_provider.dart';
import 'package:simple_shot_timer/providers/video_providers.dart';
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/screens/video_import_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/services/video/clip_picker.dart';
import 'package:simple_shot_timer/services/video/video_work_dir.dart';
import 'package:simple_shot_timer/utils/cancel_token.dart';

import 'roboto.dart';

/// One saved string, kept as the database keeps it: a write changes what
/// the next read returns.
class _Store implements DatabaseService {
  _Store(this.string);

  TimerString string;
  final writes = <({String? label, String? notes, int? penaltyMs})>[];

  /// Writes throw, as with a full or broken database.
  var failing = false;

  /// How long a read takes.
  var readTime = Duration.zero;

  @override
  Future<void> updateStringMeta(int id,
      {String? label, String? notes, int? penaltyMs}) async {
    if (failing) throw Exception('database or disk is full');
    writes.add((label: label, notes: notes, penaltyMs: penaltyMs));
    string = string.copyWith(label: label, notes: notes, penaltyMs: penaltyMs);
  }

  @override
  Future<TimerString?> getString(int id) async {
    final read = string;
    if (readTime > Duration.zero) await Future<void>.delayed(readTime);
    return read;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoSession extends VideoSession {
  _NoSession() : super(Directory('session'));

  @override
  Future<void> dispose() async {}
}

class _NoWorkDir extends VideoWorkDir {
  @override
  Future<VideoSession> createSession() async => _NoSession();
}

/// The picker, closed after a second without a video.
class _NoPick implements ClipPicker {
  @override
  Future<String?> pick(
    ClipSource source,
    VideoSession session, {
    void Function(double fraction)? onCopyProgress,
    CancelToken? cancel,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return null;
  }
}

const _saveFailed = 'Your changes couldn’t be saved. Please try again.';

/// Issue #116: what is typed into Label or Notes is kept, however the page
/// is left. No Save button and no Done key is needed.
void main() {
  // Roboto from the Flutter SDK: the test font's square glyphs overflow the
  // stats on a 360 dp screen.
  setUpAll(loadRoboto);

  setUp(rootBundle.clear);

  late _Store store;
  late GlobalKey<NavigatorState> navigator;
  late ProviderContainer container;

  final label = find.widgetWithText(TextField, 'Label');
  final notes = find.widgetWithText(TextField, 'Notes');

  /// Opens Review for the stored string over a page that stands for
  /// History.
  Future<void> openReview(WidgetTester tester, {bool video = false}) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 1600 * 3);
    addTearDown(tester.view.reset);
    store = _Store(TimerString(
      id: 1,
      createdAt: DateTime(2026, 12, 21),
      drillMode: DrillMode.standard,
      delayMode: DelayMode.instant,
      delayUsedMs: 0,
      pars: const [],
      shots: [Shot(index: 0, timeMs: 1500)],
      source: video ? StringSource.video : StringSource.live,
      videoStartMs: video ? 1000 : null,
    ));
    navigator = GlobalKey<NavigatorState>();
    container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(store),
      videoWorkDirProvider.overrideWithValue(_NoWorkDir()),
      clipPickerProvider.overrideWithValue(_NoPick()),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: navigator,
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(body: Text('history')),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('history').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const ReviewScreen(stringId: 1)));
    await tester.pumpAndSettle();
    expect(label, findsOneWidget);
    expect(notes, findsOneWidget);
  }

  testWidgets('a note is saved once typing stops, with no Done key',
      (tester) async {
    await openReview(tester);

    await tester.enterText(notes, 'Grip');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(notes, 'Grip slipped');
    await tester.pump(const Duration(milliseconds: 599));
    expect(store.writes, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    expect(store.writes.single.notes, 'Grip slipped');
    expect(store.string.notes, 'Grip slipped');
  });

  testWidgets('Back right after typing saves the label and the note',
      (tester) async {
    await openReview(tester);

    await tester.enterText(label, 'Stage 3');
    await tester.enterText(notes, 'Grip slipped');
    await tester.binding.handlePopRoute();
    await tester.pump();
    // Before the page has slid away: History shows the label at once.
    expect(store.writes.single.label, 'Stage 3');
    expect(store.writes.single.notes, 'Grip slipped');

    await tester.pumpAndSettle();
    expect(find.text('history'), findsOneWidget);
    expect(find.byType(ReviewScreen), findsNothing);
    expect(store.writes, hasLength(1));
  });

  testWidgets('a page taken away without Back saves too', (tester) async {
    await openReview(tester);

    await tester.enterText(notes, 'Grip slipped');
    navigator.currentState!.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('another page'))));
    // Half a second: the page is gone, and the wait that follows typing is
    // not over yet, so only the closing page can have saved.
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(ReviewScreen, skipOffstage: false), findsNothing);
    expect(store.writes.single.notes, 'Grip slipped');
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes, hasLength(1));
  });

  testWidgets('the app going to the background saves', (tester) async {
    await openReview(tester);
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    await tester.enterText(notes, 'Grip slipped');
    // Home: "inactive" comes at once, "paused" only when the app is hidden,
    // and the app can be gone before that.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(store.writes.single.notes, 'Grip slipped');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(store.writes, hasLength(1));
  });

  testWidgets('Done on the label saves at once and closes the keyboard',
      (tester) async {
    await openReview(tester);

    await tester.enterText(label, 'Stage 3');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(store.writes.single.label, 'Stage 3');
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a tap beside the field or a scroll closes the keyboard',
      (tester) async {
    // Issue #160: the keyboard of the notes has no Done key.
    await openReview(tester);
    // Low enough for the page to scroll.
    tester.view.physicalSize = const Size(360 * 3, 500 * 3);
    await tester.pumpAndSettle();
    final date = find.textContaining('Dec 21, 2026');
    final page = find.byType(ListView);

    for (final field in [label, notes]) {
      for (final (how, close) in [
        ('a tap', () => tester.tap(date)),
        ('a scroll', () => tester.drag(page, const Offset(0, -60))),
        (
          'a scroll on the field',
          () => tester.drag(field, const Offset(0, -60))
        ),
      ]) {
        await tester.showKeyboard(field);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        await close();
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse,
            reason: '$how, ${field.describeMatch(Plurality.one)}');
        await tester.drag(page, const Offset(0, 400));
        await tester.pumpAndSettle();
      }
    }

    // Not a scroll inside a note that is longer than its field.
    await tester.enterText(
        notes, [for (var i = 0; i < 12; i++) '$i'].join('\n'));
    await tester.pumpAndSettle();
    final inside = tester
        .state<ScrollableState>(
            find.descendant(of: notes, matching: find.byType(Scrollable)))
        .position;
    final before = inside.pixels;
    expect(before, greaterThan(0));
    await tester.drag(notes, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(inside.pixels, lessThan(before));
    expect(tester.testTextInput.isVisible, isTrue);

    // Return makes a new line, and what was typed is saved as before.
    await tester.tap(notes);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.setClientArgs!['inputAction'],
        'TextInputAction.newline');
    await tester.enterText(notes, 'Grip slipped');
    await tester.tap(date);
    await tester.pumpAndSettle(ReviewScreen.autosaveDelay);
    expect(store.string.notes, 'Grip slipped');
  });

  testWidgets('what is typed while a save is read back stays in the field',
      (tester) async {
    await openReview(tester);
    store.readTime = const Duration(milliseconds: 50);

    await tester.enterText(label, 'Stage');
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes.single.label, 'Stage');
    // Saved, and being read again. The typing goes on meanwhile.
    await tester.enterText(label, 'Stage 3');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Stage 3'), findsOneWidget);
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes.last.label, 'Stage 3');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Stage 3'), findsOneWidget);
  });

  testWidgets('a save read back late does not undo what was typed since',
      (tester) async {
    await openReview(tester);
    // A read takes almost as long as the wait after typing: the first save
    // is read back just before the second one is made.
    store.readTime =
        ReviewScreen.autosaveDelay - const Duration(milliseconds: 1);

    await tester.enterText(label, 'Stage');
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes.single.label, 'Stage');
    await tester.enterText(label, 'Stage 3');
    // In one step: "Stage" comes back, "Stage 3" is saved, and only then
    // is the page built again.
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes.last.label, 'Stage 3');
    expect(find.widgetWithText(TextField, 'Stage 3'), findsOneWidget);

    await tester.pump(ReviewScreen.autosaveDelay);
    expect(find.widgetWithText(TextField, 'Stage 3'), findsOneWidget);
    expect(store.writes, hasLength(2));
  });

  testWidgets('what was saved elsewhere shows, also after a save from here',
      (tester) async {
    await openReview(tester);

    await tester.enterText(label, 'Stage 3');
    await tester.enterText(notes, 'Grip slipped');
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes, hasLength(1));

    // The editor, open over Review, saves another label and a penalty.
    store.string = store.string.copyWith(label: 'Stage 4', penaltyMs: 2000);
    container.invalidate(stringByIdProvider(1));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Stage 4'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Grip slipped'), findsOneWidget);
    expect(find.text('Penalty: 2.00s'), findsOneWidget);

    await tester.tap(find.byTooltip('Add 1 s of penalty'));
    await tester.pumpAndSettle();
    expect(
      store.writes.last,
      (label: 'Stage 4', notes: 'Grip slipped', penaltyMs: 3000),
    );
  });

  testWidgets('a failed save says so once, keeps the text and is tried again',
      (tester) async {
    await openReview(tester);
    store.failing = true;

    await tester.enterText(notes, 'Grip');
    await tester.pump(ReviewScreen.autosaveDelay);
    await tester.pump();
    expect(find.text(_saveFailed), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Grip'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Still failing: no second message waits behind the first.
    await tester.enterText(notes, 'Grip slipped');
    await tester.pump(ReviewScreen.autosaveDelay);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(_saveFailed), findsNothing);
    expect(store.writes, isEmpty);

    store.failing = false;
    await tester.enterText(notes, 'Grip slipped twice');
    await tester.pump(ReviewScreen.autosaveDelay);
    expect(store.writes.single.notes, 'Grip slipped twice');

    // After a save that worked, a new failure is told again.
    store.failing = true;
    await tester.enterText(notes, 'Grip slipped three times');
    await tester.pump(ReviewScreen.autosaveDelay);
    await tester.pump();
    expect(find.text(_saveFailed), findsOneWidget);
  });

  testWidgets('a save that fails as the page closes is told on the page below',
      (tester) async {
    await openReview(tester);
    store.failing = true;

    await tester.enterText(label, 'Stage 3');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('history'), findsOneWidget);
    expect(find.text(_saveFailed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Choose video again opens with the label typed a moment ago',
      (tester) async {
    await openReview(tester, video: true);

    await tester.enterText(label, 'Stage 3');
    await tester.tap(find.text('Choose video again'));
    await tester.pump();
    await tester.pump();

    expect(store.writes.single.label, 'Stage 3');
    final import = tester.widget<VideoImportScreen>(
        find.byType(VideoImportScreen, skipOffstage: false));
    expect(import.reopen!.label, 'Stage 3');

    // The picker closes without a video, and the import page with it.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(VideoImportScreen, skipOffstage: false), findsNothing);
    expect(find.widgetWithText(TextField, 'Stage 3'), findsOneWidget);
  });
}
