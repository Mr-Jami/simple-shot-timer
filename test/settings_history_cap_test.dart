// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/settings_screen.dart';
import 'package:simple_shot_timer/screens/undo_flows.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/services/settings_service.dart';

import 'drill_controls_driver.dart';

/// A database that holds [saved] strings and says what was asked of it.
class _Db implements DatabaseService {
  _Db(this.saved);

  int saved;

  /// What was asked of the database, in the order it got there.
  final log = <String>[];

  /// While set, a count waits here before it answers.
  Completer<void>? slowCount;

  /// While set, a count throws this.
  Object? countFailure;

  /// While set, a prune throws this and deletes nothing.
  Object? pruneFailure;

  @override
  Future<List<TimerString>> listStrings(
      {int limit = 200, int offset = 0}) async {
    return const [];
  }

  @override
  Future<int> countStrings() async {
    log.add('count');
    final slowCount = this.slowCount;
    if (slowCount != null) await slowCount.future;
    final failure = countFailure;
    if (failure != null) throw failure;
    return saved;
  }

  @override
  Future<void> pruneToCap(int historyCap) async {
    final failure = pruneFailure;
    if (failure != null) throw failure;
    log.add('prune $historyCap');
    if (saved > historyCap) saved = historyCap;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Issue #123: "Keep most recent" set below the number of saved strings
/// asks before anything is deleted, and deletes with the answer.
void main() {
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  const label = 'Keep most recent';
  const question = 'Delete the oldest strings?';
  const failed = 'The strings couldn’t be deleted. Try again.';

  late ProviderContainer container;
  late SharedPreferences prefs;
  late _Db db;

  int cap() => container.read(settingsProvider).historyCap;
  int storedCap() => SettingsService(prefs).load().historyCap;

  /// What the question says about [count] strings.
  Finder toDelete(int count) =>
      find.text('Strings to delete: $count. They can’t be brought back.');

  /// Pumps the Settings tab with [saved] strings in History, tall enough
  /// to show the whole page at once.
  Future<void> pumpSettings(
    WidgetTester tester, {
    required int saved,
    AppSettings settings = const AppSettings(),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 3000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await SettingsService(prefs).save(settings);
    db = _Db(saved);
    // Never disposed, as in timer_notifier_test: the timer's own cleanup
    // reads a provider, which a container being disposed refuses.
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
    ]);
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
        home: Scaffold(body: SettingsScreen()),
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.text('Settings').evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(find.text(label), findsOneWidget);
  }

  final sliderOfRow =
      find.descendant(of: row(label), matching: find.byType(Slider));
  Slider slider(WidgetTester tester) => tester.widget<Slider>(sliderOfRow);

  /// Moves the slider to [value] with the finger still on it.
  Future<void> dragTo(WidgetTester tester, double value) async {
    slider(tester).onChanged!(value);
    await tester.pump();
  }

  /// Lifts the finger at [value].
  Future<void> letGo(WidgetTester tester, double value) async {
    slider(tester).onChangeEnd!(value);
    await tester.pumpAndSettle();
  }

  /// A drag that ends on [value].
  Future<void> slideTo(WidgetTester tester, double value) async {
    await dragTo(tester, value);
    await letGo(tester, value);
  }

  /// Taps the value, which reads [shown], types [typed] and confirms.
  Future<void> type(WidgetTester tester, String shown, String typed) async {
    await tester.tap(readout(label, shown));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), typed);
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String button) async {
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(button),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('while the slider moves nothing is asked and nothing is stored',
      (tester) async {
    await pumpSettings(tester, saved: 500);

    await dragTo(tester, 300);
    await dragTo(tester, 100);
    await tester.pumpAndSettle();

    // The row follows the finger.
    expect(readout(label, '100 strings'), findsOneWidget);
    expect(slider(tester).value, 100);
    expect(find.byType(AlertDialog), findsNothing);
    // A string saved now is pruned with the value from before.
    expect(cap(), 500);
    expect(storedCap(), 500);
    expect(db.log, isEmpty);
  });

  testWidgets('let go below the number of saved strings, it asks first',
      (tester) async {
    await pumpSettings(tester, saved: 500);

    await slideTo(tester, 100);

    expect(find.text(question), findsOneWidget);
    expect(toDelete(400), findsOneWidget);
    // Red, like the other delete on this page that nothing brings back.
    final delete = find.widgetWithText(FilledButton, 'Delete');
    expect(
      tester.widget<FilledButton>(delete).style?.backgroundColor?.resolve({}),
      Theme.of(tester.element(delete)).colorScheme.error,
    );
    // Not before the answer.
    expect(cap(), 500);
    expect(storedCap(), 500);
    expect(db.log, ['count']);
    expect(db.saved, 500);
  });

  testWidgets('Cancel puts the slider back and deletes nothing',
      (tester) async {
    await pumpSettings(tester, saved: 500);
    await slideTo(tester, 100);

    await answer(tester, 'Cancel');

    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(slider(tester).value, 500);
    expect(cap(), 500);
    expect(storedCap(), 500);
    expect(db.log, ['count']);
    expect(db.saved, 500);
  });

  testWidgets('a tap beside the question is a Cancel', (tester) async {
    await pumpSettings(tester, saved: 500);
    await slideTo(tester, 100);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(storedCap(), 500);
    expect(db.saved, 500);
  });

  testWidgets('Delete deletes at once and keeps the new value', (tester) async {
    await pumpSettings(tester, saved: 500);
    await slideTo(tester, 100);

    await answer(tester, 'Delete');

    expect(find.byType(AlertDialog), findsNothing);
    // Now, not when the next string is saved.
    expect(db.log, ['count', 'prune 100']);
    expect(db.saved, 100);
    expect(readout(label, '100 strings'), findsOneWidget);
    expect(slider(tester).value, 100);
    expect(cap(), 100);
    expect(storedCap(), 100);
    // No message: the question was the notice.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('at or above the number of saved strings nothing is asked',
      (tester) async {
    await pumpSettings(tester, saved: 150);

    // Lower than before, with room for every string.
    await slideTo(tester, 300);
    expect(find.byType(AlertDialog), findsNothing);
    expect(storedCap(), 300);

    // Exactly as many as are saved.
    await slideTo(tester, 150);
    expect(find.byType(AlertDialog), findsNothing);
    expect(cap(), 150);
    expect(storedCap(), 150);
    expect(readout(label, '150 strings'), findsOneWidget);

    // Higher again.
    await slideTo(tester, 5000);
    expect(find.byType(AlertDialog), findsNothing);
    expect(storedCap(), 5000);
    expect(db.log, ['count', 'count', 'count']);
    expect(db.saved, 150);
  });

  testWidgets('one string too many is asked about as well', (tester) async {
    await pumpSettings(tester, saved: 151);

    await slideTo(tester, 150);

    expect(toDelete(1), findsOneWidget);
    await answer(tester, 'Delete');
    expect(db.log, ['count', 'prune 150']);
    expect(storedCap(), 150);
  });

  testWidgets('a typed value is asked about in the same way', (tester) async {
    await pumpSettings(tester, saved: 500);

    await type(tester, '500 strings', '50');

    // The dialog of the number has closed, the question is open.
    expect(find.byType(TextField), findsNothing);
    expect(find.text(question), findsOneWidget);
    expect(toDelete(450), findsOneWidget);
    expect(readout(label, '50 strings'), findsOneWidget);
    expect(storedCap(), 500);

    await answer(tester, 'Cancel');
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(storedCap(), 500);
    expect(db.saved, 500);

    // Typed again, the number that was refused is asked about again.
    await type(tester, '500 strings', '50');
    expect(toDelete(450), findsOneWidget);
    await answer(tester, 'Delete');
    expect(db.log, ['count', 'count', 'prune 50']);
    expect(readout(label, '50 strings'), findsOneWidget);
    expect(storedCap(), 50);
  });

  testWidgets('a typed value with room for every string is stored unasked',
      (tester) async {
    await pumpSettings(tester, saved: 120);

    // Typed between two steps of the slider: it takes the nearest.
    await type(tester, '500 strings', '1234');

    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '1250 strings'), findsOneWidget);
    expect(storedCap(), 1250);
    expect(db.saved, 120);
  });

  testWidgets('a drag asks once, when the finger lifts', (tester) async {
    await pumpSettings(
      tester,
      saved: 2000,
      settings: const AppSettings(historyCap: 2000),
    );
    final track = tester.getRect(sliderOfRow);
    Offset at(double part) =>
        Offset(track.left + track.width * part, track.center.dy);

    // Down on the far right and moving left, above the number of saved
    // strings at first.
    final finger = await tester.startGesture(at(0.9));
    await tester.pump();
    await finger.moveTo(at(0.8));
    await tester.pump();
    await finger.moveTo(at(0.7));
    await tester.pump();
    expect(slider(tester).value, greaterThan(2000));
    // Across the number of saved strings and far below it.
    for (final part in [0.5, 0.3, 0.2, 0.1]) {
      await finger.moveTo(at(part));
      await tester.pump();
    }
    final reached = slider(tester).value.round();
    expect(reached, lessThan(1000));
    expect(reached % 50, 0);
    expect(find.byType(AlertDialog), findsNothing);
    expect(storedCap(), 2000);
    expect(db.log, isEmpty);

    await finger.up();
    await tester.pumpAndSettle();

    expect(find.text(question), findsOneWidget);
    expect(toDelete(2000 - reached), findsOneWidget);
    expect(db.log, ['count']);

    await answer(tester, 'Delete');
    expect(db.log, ['count', 'prune $reached']);
    expect(storedCap(), reached);
    expect(readout(label, '$reached strings'), findsOneWidget);
  });

  testWidgets('a step with a screen reader is asked about too', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpSettings(tester, saved: 600);
    final node = tester.getSemantics(sliderOfRow);

    tester.semantics.decrease(
      find.semantics.byPredicate((n) => n.id == node.id),
    );
    await tester.pumpAndSettle();

    // One step of the slider below 500.
    expect(toDelete(150), findsOneWidget);
    expect(storedCap(), 500);
    await answer(tester, 'Delete');
    expect(db.log, ['count', 'prune 450']);
    expect(storedCap(), 450);
    handle.dispose();
  });

  testWidgets('let go where it was picked up, nothing is asked',
      (tester) async {
    // One over, as after an Undo: no reason to ask about a value that has
    // been in use all along.
    await pumpSettings(tester, saved: 501);

    await dragTo(tester, 300);
    await dragTo(tester, 500);
    await letGo(tester, 500);
    // And a tap on the spot the slider is at.
    await letGo(tester, 500);

    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(storedCap(), 500);
    expect(db.log, isEmpty);
  });

  testWidgets('a value above the stored one is asked about if it costs strings',
      (tester) async {
    // Set low by a version that did not ask, with no string saved since.
    await pumpSettings(
      tester,
      saved: 500,
      settings: const AppSettings(historyCap: 50),
    );

    await slideTo(tester, 200);

    expect(toDelete(300), findsOneWidget);
    await answer(tester, 'Cancel');
    expect(readout(label, '50 strings'), findsOneWidget);
    expect(storedCap(), 50);
    expect(db.saved, 500);
  });

  testWidgets('a delete that fails puts the slider back and says so',
      (tester) async {
    await pumpSettings(tester, saved: 500);
    db.pruneFailure = Exception('disk full');
    await slideTo(tester, 100);

    await answer(tester, 'Delete');

    expect(find.text(failed), findsOneWidget);
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(slider(tester).value, 500);
    // The value that would delete them at the next save is not stored.
    expect(cap(), 500);
    expect(storedCap(), 500);
    expect(db.saved, 500);

    // Tried again, it goes through.
    db.pruneFailure = null;
    await slideTo(tester, 100);
    await answer(tester, 'Delete');
    expect(db.saved, 100);
    expect(storedCap(), 100);
  });

  testWidgets('strings that cannot be counted: no lower value is taken',
      (tester) async {
    await pumpSettings(tester, saved: 500);
    db.countFailure = Exception('database is locked');

    await slideTo(tester, 100);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(failed), findsOneWidget);
    expect(readout(label, '500 strings'), findsOneWidget);
    expect(storedCap(), 500);

    // A higher one deletes nothing the stored one would not delete.
    await slideTo(tester, 1000);
    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '1000 strings'), findsOneWidget);
    expect(storedCap(), 1000);
    expect(db.log, ['count', 'count']);
  });

  testWidgets('a count that fails for a change already left behind says '
      'nothing', (tester) async {
    await pumpSettings(tester, saved: 500);
    db.slowCount = Completer();
    db.countFailure = Exception('database is locked');
    await slideTo(tester, 100);

    // The finger is down again when the count gives up.
    await dragTo(tester, 300);
    db.slowCount!.complete();
    db.slowCount = null;
    await tester.pumpAndSettle();

    expect(find.text(failed), findsNothing);
    expect(readout(label, '300 strings'), findsOneWidget);
    expect(storedCap(), 500);
  });

  testWidgets('a change made while the strings are counted is the one asked '
      'about', (tester) async {
    await pumpSettings(tester, saved: 500);
    db.slowCount = Completer();

    // Let go at 100, and moved on before the count is back.
    await slideTo(tester, 100);
    await slideTo(tester, 300);
    expect(find.byType(AlertDialog), findsNothing);

    db.slowCount!.complete();
    await tester.pumpAndSettle();

    // One question, about where the slider is now.
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(toDelete(200), findsOneWidget);
    expect(readout(label, '300 strings'), findsOneWidget);
    await answer(tester, 'Delete');
    expect(find.byType(AlertDialog), findsNothing);
    expect(db.log, ['count', 'count', 'prune 300']);
    expect(storedCap(), 300);
  });

  testWidgets('let go twice on one spot while the strings are counted, it asks '
      'once', (tester) async {
    await pumpSettings(tester, saved: 500);
    db.slowCount = Completer();
    await slideTo(tester, 100);
    // A tap on the spot the slider is at: no value on the way.
    await letGo(tester, 100);

    db.slowCount!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    await answer(tester, 'Cancel');
    expect(find.byType(AlertDialog), findsNothing);
    expect(storedCap(), 500);
  });

  testWidgets('a drag begun while the strings are counted is not interrupted',
      (tester) async {
    await pumpSettings(tester, saved: 500);
    db.slowCount = Completer();
    await slideTo(tester, 100);

    // The finger is down again when the count comes back.
    await dragTo(tester, 250);
    db.slowCount!.complete();
    db.slowCount = null;
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(readout(label, '250 strings'), findsOneWidget);
    expect(storedCap(), 500);

    await letGo(tester, 250);
    expect(toDelete(250), findsOneWidget);
  });

  testWidgets('Delete takes away an Undo that still shows, Cancel leaves it',
      (tester) async {
    await pumpSettings(tester, saved: 500);
    // The Undo of a string deleted in History a moment ago, as it stays
    // with a screen reader (issue #117).
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    var undone = false;
    showUndoSnack(
      ScaffoldMessenger.of(tester.element(find.byType(SettingsScreen))),
      text: 'String deleted',
      onUndo: () => undone = true,
    );
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await slideTo(tester, 100);
    await answer(tester, 'Cancel');
    expect(find.text('Undo'), findsOneWidget);

    await slideTo(tester, 100);
    await answer(tester, 'Delete');
    // It would bring back a string older than the ones that stay.
    expect(find.text('Undo'), findsNothing);
    expect(find.text('String deleted'), findsNothing);
    expect(undone, isFalse);
    expect(db.saved, 100);
  });

  group('Reset settings only', () {
    Future<void> reset(WidgetTester tester) async {
      await tester.tap(find.text('Delete all data and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset settings only'));
      await tester.pumpAndSettle();
    }

    testWidgets('leaves "Keep most recent" alone when the default would cost '
        'strings', (tester) async {
      await pumpSettings(
        tester,
        saved: 800,
        settings: const AppSettings(
          historyCap: 2000,
          themeMode: AppThemeMode.dark,
          visualFlash: false,
        ),
      );

      await reset(tester);

      expect(readout(label, '2000 strings'), findsOneWidget);
      expect(cap(), 2000);
      expect(storedCap(), 2000);
      // Every other setting is back at its default, on the phone too.
      final settings = container.read(settingsProvider);
      expect(settings.themeMode, const AppSettings().themeMode);
      expect(settings.visualFlash, const AppSettings().visualFlash);
      expect(prefs.getKeys(), {'history_cap'});
      // Nothing was deleted, and nothing asked.
      expect(find.byType(AlertDialog), findsNothing);
      expect(db.saved, 800);
      expect(db.log, ['count']);
    });

    testWidgets('puts it back to the default when that has room for every '
        'string', (tester) async {
      await pumpSettings(
        tester,
        saved: 500,
        settings: const AppSettings(historyCap: 2000),
      );

      await reset(tester);

      expect(readout(label, '500 strings'), findsOneWidget);
      expect(cap(), 500);
      expect(prefs.getKeys(), isEmpty);
      expect(db.saved, 500);
    });

    testWidgets('shows the default after a value set a moment before',
        (tester) async {
      await pumpSettings(tester, saved: 120);
      await slideTo(tester, 1000);
      expect(storedCap(), 1000);

      await reset(tester);

      // The slider holds no value of its own once one is stored.
      expect(readout(label, '500 strings'), findsOneWidget);
      expect(slider(tester).value, 500);
      expect(cap(), 500);
    });

    testWidgets('has nothing to keep when the default is in use',
        (tester) async {
      // More strings than it keeps, as after an Undo or a save by a run
      // that began under a higher value.
      await pumpSettings(tester, saved: 800);

      await reset(tester);

      expect(cap(), 500);
      expect(prefs.getKeys(), isEmpty);
      expect(db.log, isEmpty);
    });

    testWidgets('puts a value below the default back to it', (tester) async {
      // The default keeps more strings than the value in use, not fewer.
      await pumpSettings(
        tester,
        saved: 800,
        settings: const AppSettings(historyCap: 300),
      );

      await reset(tester);

      expect(readout(label, '500 strings'), findsOneWidget);
      expect(cap(), 500);
      expect(prefs.getKeys(), isEmpty);
      expect(db.log, isEmpty);
    });

    testWidgets('leaves it alone when the strings cannot be counted',
        (tester) async {
      await pumpSettings(
        tester,
        saved: 800,
        settings: const AppSettings(historyCap: 2000),
      );
      db.countFailure = Exception('database is locked');

      await reset(tester);

      expect(cap(), 2000);
      expect(storedCap(), 2000);
    });
  });
}
