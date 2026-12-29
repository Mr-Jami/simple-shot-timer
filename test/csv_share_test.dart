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
import 'package:simple_shot_timer/screens/csv_flows.dart';
import 'package:simple_shot_timer/screens/history_screen.dart';
import 'package:simple_shot_timer/screens/review_screen.dart';
import 'package:simple_shot_timer/services/database_service.dart';

import 'roboto.dart';

const _failed = 'The CSV file couldn’t be shared. Try again.';

class _SavedRunDatabase implements DatabaseService {
  _SavedRunDatabase(this.run);
  final TimerString run;

  @override
  Future<TimerString?> getString(int id) async => run;

  @override
  Future<List<TimerString>> listStrings(
          {int limit = 200, int offset = 0}) async =>
      [run];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRoboto);
  late Directory temp;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final run = TimerString(
    id: 1,
    createdAt: DateTime(2026, 10, 23),
    drillMode: DrillMode.standard,
    delayMode: DelayMode.instant,
    delayUsedMs: 0,
    pars: const [],
    shots: [Shot(index: 0, timeMs: 1500)],
  );

  setUp(() {
    rootBundle.clear();
    temp = Directory.systemTemp.createTempSync('sst_csv_share_');
    messenger.setMockMethodCallHandler(
        paths,
        (call) async =>
            call.method == 'getTemporaryDirectory' ? temp.path : null);
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(share, null);
    await temp.delete(recursive: true);
  });

  Future<void> showScreen(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(_SavedRunDatabase(run)),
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
    // Localization loads from the asset bundle asynchronously in widget tests.
    for (var i = 0;
        find.byType(screen.runtimeType).evaluate().isEmpty && i < 200;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> waitForShare(MethodCall? Function() call) async {
    for (var i = 0; i < 200 && call() == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpUntilShare(
      WidgetTester tester, MethodCall? Function() call) async {
    for (var i = 0; i < 150 && call() == null; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  void expectAnchor(MethodCall call, Rect button) {
    expect(call.method, 'shareFiles');
    final args = call.arguments as Map<Object?, Object?>;
    final rect = Rect.fromLTWH(
      (args['originX'] as num).toDouble(),
      (args['originY'] as num).toDouble(),
      (args['originWidth'] as num).toDouble(),
      (args['originHeight'] as num).toDouble(),
    );
    expect(rect.isEmpty, isFalse);
    expect(rect.contains(button.center), isTrue);
    expect(rect.width, lessThanOrEqualTo(button.width + 16));
    expect(rect.height, lessThanOrEqualTo(button.height + 16));
    final path = (args['paths'] as List<Object?>).single as String;
    expect(File(path).readAsStringSync(), contains('shot'));
  }

  testWidgets('Review shares CSV anchored to its visible share button',
      (tester) async {
    MethodCall? call;
    messenger.setMockMethodCallHandler(share, (c) async {
      call = c;
      return 'dev.fluttercommunity.plus/share/unavailable';
    });
    await showScreen(tester, const ReviewScreen(stringId: 1));
    final button = find.byTooltip('Share CSV');
    final rect = tester.getRect(button);
    await tester.runAsync(() async {
      await tester.tap(button);
      await waitForShare(() => call);
    });
    await tester.pumpAndSettle();
    expect(call, isNotNull);
    expectAnchor(call!, rect);
  });

  testWidgets('History shares CSV anchored to its overflow button',
      (tester) async {
    MethodCall? call;
    messenger.setMockMethodCallHandler(share, (c) async {
      call = c;
      return 'dev.fluttercommunity.plus/share/unavailable';
    });
    await showScreen(tester, const HistoryScreen());
    final button = find.byType(PopupMenuButton<String>);
    final rect = tester.getRect(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export all to CSV'));
    await pumpUntilShare(tester, () => call);
    expect(call, isNotNull);
    expectAnchor(call!, rect);
  });

  testWidgets('Review ignores Share while the share sheet is open',
      (tester) async {
    final calls = <MethodCall>[];
    final sheet = Completer<String>();
    // The app would take a sheet left open for open in the next test too.
    addTearDown(() {
      if (!sheet.isCompleted) sheet.complete('');
    });
    messenger.setMockMethodCallHandler(share, (c) {
      calls.add(c);
      if (calls.length == 1) return sheet.future;
      // What share_plus answers on iOS while its sheet is up (issue #113).
      throw PlatformException(
          code: 'error', message: 'sharePositionOrigin: argument must be set');
    });
    await showScreen(tester, const ReviewScreen(stringId: 1));
    final button = find.byTooltip('Share CSV');
    await tester.runAsync(() async {
      await tester.tap(button);
      await waitForShare(() => calls.firstOrNull);
      await tester.tap(button);
      // Long enough for a second request to write its file and arrive.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    final messages = [
      for (final text in tester.widgetList<Text>(find.descendant(
          of: find.byType(SnackBar), matching: find.byType(Text))))
        text.data,
    ];
    await tester.runAsync(() async {
      sheet.complete('');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    expect((calls: calls.length, messages: messages.join()),
        (calls: 1, messages: ''));
  });

  /// Taps Share twice, the second time once [answer] to the first is in,
  /// and returns how often the share sheet was asked for.
  Future<int> shareOneAfterTheOther(
      WidgetTester tester, String Function() answer) async {
    var calls = 0;
    messenger.setMockMethodCallHandler(share, (_) async {
      calls++;
      return answer();
    });
    await showScreen(tester, const ReviewScreen(stringId: 1));
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Share CSV'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
    }
    return calls;
  }

  testWidgets('Review shares again once the share sheet has closed',
      (tester) async {
    expect(await shareOneAfterTheOther(tester, () => ''), 2);
  });

  testWidgets('Review shares again after a share that failed', (tester) async {
    expect(
        await shareOneAfterTheOther(
            tester,
            () => throw PlatformException(
                code: 'error', message: 'share sheet unavailable')),
        2);
  });

  testWidgets('Review tells the user when iOS rejects sharing', (tester) async {
    MethodCall? call;
    messenger.setMockMethodCallHandler(share, (c) async {
      call = c;
      throw PlatformException(
          code: 'error', message: 'share sheet unavailable');
    });
    await showScreen(tester, const ReviewScreen(stringId: 1));
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Share CSV'));
      await waitForShare(() => call);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();
    expect(find.text(_failed), findsOneWidget);
    expect(find.textContaining('unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('History reports a share-sheet failure', (tester) async {
    MethodCall? call;
    messenger.setMockMethodCallHandler(share, (c) async {
      call = c;
      throw PlatformException(
          code: 'error', message: 'share sheet unavailable');
    });
    await showScreen(tester, const HistoryScreen());
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export all to CSV'));
    await pumpUntilShare(tester, () => call);
    expect(call, isNotNull);
    await tester.pump();
    expect(find.text(_failed), findsOneWidget);
    expect(find.textContaining('unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full storage is named, with what to do about it',
      (tester) async {
    await showScreen(tester, const HistoryScreen());
    await shareCsv(
      tester.element(find.byType(PopupMenuButton<String>)),
      subject: 'x',
      write: (_) async => throw const FileSystemException(
          'write failed', '/tmp/x.csv', OSError('No space left', 28)),
    );
    await tester.pump();
    expect(
      find.text('Your phone’s storage is full. '
          'Free up some space and try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
