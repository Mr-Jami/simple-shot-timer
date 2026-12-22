// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/services/database_service.dart';

/// The saved strings, newest first, as the database lists them. A delete
/// can be held back, to look at the time before it has reached the
/// database.
class _Db implements DatabaseService {
  _Db(this.strings);

  List<TimerString> strings;

  /// What was asked of the database, in the order it got there.
  final log = <String>[];

  /// While set, a delete waits here before it reaches the database.
  Completer<void>? gate;

  /// While set, a delete that has reached the database waits here before
  /// it answers.
  Completer<void>? answer;

  /// The next delete, prune or write of a string throws this.
  Object? failure;

  /// While set, a read that has its strings waits here before it answers.
  Completer<void>? slowRead;

  /// How many strings a read gives at most. The app's is 200.
  int? reach;

  @override
  Future<List<TimerString>> listStrings(
      {int limit = 200, int offset = 0}) async {
    log.add('list');
    final read = [...strings.take(reach ?? strings.length)];
    final slowRead = this.slowRead;
    if (slowRead != null) await slowRead.future;
    return read;
  }

  @override
  Future<TimerString?> takeString(int id) async {
    // Not awaited without a gate: the database gets its calls in the order
    // they are made.
    final gate = this.gate;
    if (gate != null) await gate.future;
    final failure = this.failure;
    if (failure != null) {
      this.failure = null;
      throw failure;
    }
    log.add('take $id');
    final at = strings.indexWhere((s) => s.id == id);
    final taken = at < 0 ? null : strings.removeAt(at);
    final answer = this.answer;
    if (answer != null) await answer.future;
    return taken;
  }

  @override
  Future<void> restoreString(TimerString s) async {
    final failure = this.failure;
    if (failure != null) {
      this.failure = null;
      throw failure;
    }
    log.add('restore ${s.id}');
    strings = [...strings, s]..sort((a, b) => b.id!.compareTo(a.id!));
  }

  @override
  Future<void> deleteAll() async {
    log.add('deleteAll');
    strings = [];
  }

  @override
  Future<int> countStrings() async => strings.length;

  @override
  Future<void> pruneToCap(int historyCap) async {
    final failure = this.failure;
    if (failure != null) {
      this.failure = null;
      throw failure;
    }
    log.add('prune $historyCap');
    strings = [...strings.take(historyCap)];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Issue #117: a string leaves History at once when it is deleted, and can
/// be brought back.
void main() {
  late _Db db;
  late ProviderContainer container;

  TimerString run(int id, {String? label}) => TimerString(
        id: id,
        createdAt: DateTime(2026, 12, 22, 10, id),
        drillMode: DrillMode.standard,
        delayMode: DelayMode.instant,
        delayUsedMs: 0,
        pars: const [],
        shots: [Shot(id: id * 10, stringId: id, index: 0, timeMs: 1000 + id)],
        label: label,
      );

  HistoryNotifier history() => container.read(historyProvider.notifier);

  List<int?> shown() =>
      [for (final s in container.read(historyProvider).requireValue) s.id];

  /// What has reached the database, reads aside.
  List<String> writes() => [
        for (final entry in db.log)
          if (entry != 'list') entry,
      ];

  /// Whatever History has been told, as its page would see it.
  late List<AsyncValue<List<TimerString>>> told;

  /// What the page made of each of them: the list, or a spinner in its
  /// place.
  List<String> pageShowed() => [
        for (final s in told)
          s.when(
            data: (_) => 'list',
            error: (_, __) => 'error',
            loading: () => 'spinner',
          ),
      ];

  setUp(() async {
    db = _Db([run(3), run(2), run(1)]);
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    told = [];
    container.listen(historyProvider, (_, next) => told.add(next));
    await container.read(historyProvider.future);
    told.clear();
  });

  test('a deleted string is out of the list before the database has heard',
      () async {
    db.gate = Completer();

    final deleted = history().delete(2);

    // Within the call: the row of a swipe is gone in the frame it ends.
    expect(shown(), [3, 1]);
    expect(db.log, ['list']);

    db.gate!.complete();
    await deleted;
    await container.read(historyProvider.future);
    expect(shown(), [3, 1]);
    expect(db.strings.map((s) => s.id), [3, 1]);
    // The list never went away for a spinner: the page keeps its place.
    expect(told.where((s) => !s.hasValue), isEmpty);
  });

  test('an older string moves up into the place a deleted one leaves',
      () async {
    // History shows the newest strings only; here it reaches two.
    db.reach = 2;
    container.invalidate(historyProvider);
    await container.read(historyProvider.future);
    expect(shown(), [3, 2]);

    await history().delete(3);
    await container.read(historyProvider.future);

    expect(shown(), [2, 1]);
  });

  test('a read from before the delete does not bring the string back',
      () async {
    db.gate = Completer();
    final deleted = history().delete(2);

    // Something else has saved and asks for the list again: a label typed
    // in Review, a new string. This read still finds the string.
    container.invalidate(historyProvider);
    await container.read(historyProvider.future);
    expect(db.strings.map((s) => s.id), [3, 2, 1]);
    expect(shown(), [3, 1]);

    db.gate!.complete();
    await deleted;
    await container.read(historyProvider.future);
    expect(shown(), [3, 1]);
  });

  test('a read that began before the delete and ends after it does not either',
      () async {
    // The list is long: a read takes its time, and the delete overtakes it.
    db.slowRead = Completer();
    container.invalidate(historyProvider);
    final read = container.read(historyProvider.future);
    await pumpEventQueue();
    expect(db.log, ['list', 'list']);
    told.clear();

    await history().delete(2);
    db.slowRead!.complete();
    db.slowRead = null;
    await read;
    await pumpEventQueue();
    await container.read(historyProvider.future);

    expect(db.strings.map((s) => s.id), [3, 1]);
    expect(shown(), [3, 1]);
    // At no time since the delete either.
    expect(
      [
        for (final s in told)
          if (s.hasValue) s.requireValue.map((e) => e.id),
      ],
      everyElement(isNot(contains(2))),
    );
  });

  test('re-reading keeps the notifier, and with it what it knows', () async {
    // What the test above rests on: the strings on their way out are kept
    // in the notifier, and Riverpod runs build() again on the same one.
    final before = history();
    container.invalidate(historyProvider);
    await container.read(historyProvider.future);

    expect(identical(history(), before), isTrue);
  });

  test('Undo brings the string back as the database held it', () async {
    // The list is older than the database: a label was saved since.
    db.strings = [run(3), run(2, label: 'Stage 2'), run(1)];

    await history().delete(2);
    await history().restore(2);

    await container.read(historyProvider.future);
    expect(shown(), [3, 2, 1]);
    expect(db.strings[1].label, 'Stage 2');
    expect(writes(), ['take 2', 'restore 2']);
    expect(told.where((s) => !s.hasValue), isEmpty);
  });

  test('Undo tapped before the delete is through comes after it', () async {
    db.gate = Completer();
    final deleted = history().delete(2);
    final restored = history().restore(2);
    await pumpEventQueue();
    expect(writes(), isEmpty);

    db.gate!.complete();
    await deleted;
    await restored;

    expect(writes(), ['take 2', 'restore 2']);
    await container.read(historyProvider.future);
    expect(shown(), [3, 2, 1]);
  });

  test('a delete that fails shows the string again, with nothing to undo',
      () async {
    db.failure = Exception('disk full');

    await expectLater(history().delete(2), throwsException);

    await container.read(historyProvider.future);
    expect(shown(), [3, 2, 1]);
    // Quietly: the failed delete has been told already.
    await history().restore(2);
    expect(writes(), isEmpty);
    expect(shown(), [3, 2, 1]);
  });

  test('an Undo that fails says so, and the string stays out of the list',
      () async {
    await history().delete(2);
    db.failure = Exception('disk full');

    await expectLater(history().restore(2), throwsException);

    await container.read(historyProvider.future);
    expect(shown(), [3, 1]);
    // The Undo is used up.
    await history().restore(2);
    expect(writes(), ['take 2']);
  });

  test('only the string deleted last can be brought back', () async {
    await history().delete(2);
    await history().delete(3);

    await history().restore(2);
    expect(writes(), ['take 2', 'take 3']);
    await history().restore(3);
    expect(writes(), ['take 2', 'take 3', 'restore 3']);

    await container.read(historyProvider.future);
    expect(shown(), [3, 1]);
    // Once only.
    await history().restore(3);
    expect(writes(), ['take 2', 'take 3', 'restore 3']);
  });

  test('after Clear all no Undo brings a string back', () async {
    await history().delete(2);
    await history().deleteAll();

    await history().restore(2);

    expect(writes(), ['take 2', 'deleteAll']);
    expect(db.strings, isEmpty);
    expect(shown(), isEmpty);
  });

  test('Clear all while an Undo waits for its delete wins too', () async {
    // The delete has reached the database and has the string in hand; its
    // answer is still on the way when Clear all runs.
    db.answer = Completer();
    final deleted = history().delete(2);
    final restored = history().restore(2);
    final cleared = history().deleteAll();

    db.answer!.complete();
    await deleted;
    await cleared;
    await restored;

    expect(writes(), ['take 2', 'deleteAll']);
    expect(db.strings, isEmpty);
  });

  test('a string that was gone already leaves nothing to undo', () async {
    // Out of the database by another way: pruned by a new string.
    db.strings = [run(3), run(1)];

    await history().delete(2);
    await history().restore(2);

    expect(writes(), ['take 2']);
    await container.read(historyProvider.future);
    expect(shown(), [3, 1]);
  });

  // Issue #123: "Keep most recent" set below the number of saved strings.
  test('the strings above a number to keep are counted in the database',
      () async {
    // Three are saved, and History reaches the newest two of them.
    db.reach = 2;
    container.invalidate(historyProvider);
    await container.read(historyProvider.future);
    expect(shown(), [3, 2]);

    expect(await history().countAbove(1), 2);
    expect(await history().countAbove(2), 1);
    expect(await history().countAbove(3), 0);
    expect(await history().countAbove(50), 0);
    expect(writes(), isEmpty);
  });

  test('a prune leaves the newest strings, and the list never goes away',
      () async {
    await history().prune(2);

    await container.read(historyProvider.future);
    expect(writes(), ['prune 2']);
    expect(shown(), [3, 2]);
    // Read again without a spinner in between.
    expect(pageShowed(), isNotEmpty);
    expect(pageShowed(), everyElement('list'));
  });

  test('after a prune no Undo brings a string back', () async {
    // The oldest string, deleted by hand a moment before.
    await history().delete(1);
    await history().prune(1);

    await history().restore(1);

    expect(writes(), ['take 1', 'prune 1']);
    await container.read(historyProvider.future);
    expect(shown(), [3]);
  });

  test('a prune while an Undo waits for its delete wins too', () async {
    db.answer = Completer();
    final deleted = history().delete(1);
    final restored = history().restore(1);
    final pruned = history().prune(1);

    db.answer!.complete();
    await deleted;
    await pruned;
    await restored;

    expect(writes(), ['take 1', 'prune 1']);
    expect(db.strings.map((s) => s.id), [3]);
  });

  test('a prune that fails throws, and every string stays', () async {
    db.failure = Exception('disk full');

    await expectLater(history().prune(1), throwsException);

    await container.read(historyProvider.future);
    expect(shown(), [3, 2, 1]);
    expect(writes(), isEmpty);
  });
}
