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
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/video_export_provider.dart';
import 'package:simple_shot_timer/screens/history_screen.dart';
import 'package:simple_shot_timer/screens/video_export_dialog.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/widgets/share_code_sheet.dart';

/// The share sheet asked for again while it is open (issue #113), at the
/// places other than Review; see csv_share_test for that one.

class _Database extends Fake implements DatabaseService {
  @override
  Future<List<TimerString>> listStrings(
          {int limit = 200, int offset = 0}) async =>
      [
        TimerString(
          id: 1,
          createdAt: DateTime(2026, 10, 23),
          drillMode: DrillMode.standard,
          delayMode: DelayMode.instant,
          delayUsedMs: 0,
          pars: const [],
          shots: [Shot(index: 0, timeMs: 1500)],
        ),
      ];
}

class _Job extends Fake implements ExportJob {}

/// An export that is through at once. Its Share is the real one.
class _DoneExport extends VideoExportController {
  @override
  ExportState build(int arg) => const ExportRunning(0);

  @override
  Future<void> start(ExportJob job) async =>
      state = const ExportDone('/tmp/export.mp4', saved: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  late List<String> calls;
  late Completer<String> sheet;

  setUp(() {
    rootBundle.clear();
    temp = Directory.systemTemp.createTempSync('sst_share_twice_');
    calls = [];
    sheet = Completer();
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
    messenger.setMockMethodCallHandler(share, (c) {
      calls.add(c.method);
      if (calls.length == 1) return sheet.future;
      throw PlatformException(
          code: 'error', message: 'sharePositionOrigin: argument must be set');
    });
  });
  tearDown(() async {
    // The app would take a sheet left open for open in the next test too.
    if (!sheet.isCompleted) sheet.complete('');
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(share, null);
    await temp.delete(recursive: true);
  });

  /// Lets real files and assets through, and the frames after them.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<BuildContext> show(WidgetTester tester, Widget screen) async {
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(_Database()),
      videoExportProvider.overrideWith(_DoneExport.new),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: screen),
      ),
    ));
    await settle(tester);
    return tester.element(find.byType(screen.runtimeType));
  }

  Future<void> closeSheet(WidgetTester tester) async {
    sheet.complete('');
    await settle(tester);
  }

  testWidgets('History: Export all to CSV', (tester) async {
    await show(tester, const HistoryScreen());
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(PopupMenuButton<String>));
      await settle(tester);
      await tester.tap(find.text('Export all to CSV'));
      await settle(tester);
    }
    final messages = find.byType(SnackBar).evaluate().length;
    await closeSheet(tester);
    expect((calls: calls.length, messages: messages), (calls: 1, messages: 0));
  });

  testWidgets('Video export: Share in the result', (tester) async {
    final context = await show(tester, const SizedBox.expand());
    unawaited(showExportDialog(context, _Job()));
    await settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Share'));
      await settle(tester);
    }
    // The result stays as it was, with the sheet open and once it closed.
    final whileOpen = find.text('Saved to Photos').evaluate().length;
    await closeSheet(tester);
    final after = find.text('Saved to Photos').evaluate().length;
    expect((calls: calls.length, whileOpen: whileOpen, after: after),
        (calls: 1, whileOpen: 1, after: 1));
  });

  testWidgets('Drill or playlist: the link button', (tester) async {
    final context = await show(tester, const SizedBox.expand());
    final send = ProviderScope.containerOf(context).read(shareTextProvider);
    unawaited(showShareCodeSheet(
      context,
      title: 'Share drill',
      name: 'El Presidente',
      summary: 'Stage',
      link: 'https://example.com/d#1',
      onShare: (origin) => send('https://example.com/d#1', origin: origin),
    ));
    await settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.byIcon(Icons.share));
      await tester.tap(find.byIcon(Icons.share));
      await settle(tester);
    }
    final uncaught = tester.takeException();
    await closeSheet(tester);
    expect(
        (calls: calls.length, uncaught: uncaught), (calls: 1, uncaught: null));
  });
}
