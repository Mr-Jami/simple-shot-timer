// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/par_config.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Issue #117: a deleted string can be brought back. The real schema, run
/// on the desktop through sqflite's FFI backend.
void main() {
  late Directory dir;
  late DatabaseService db;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('db_take_restore_test');
    db = await DatabaseService.openAt(
      '${dir.path}/strings.db',
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  TimerString run(int minute, {List<int> times = const [900, 1400]}) =>
      TimerString(
        createdAt: DateTime(2026, 12, 22, 10, minute),
        drillMode: DrillMode.standard,
        delayMode: DelayMode.instant,
        delayUsedMs: 0,
        pars: const [],
        shots: [
          for (final (i, ms) in times.indexed) Shot(index: i, timeMs: ms),
        ],
      );

  /// A string as the database keeps it, without the ids of its shots: a
  /// write gives them new ones.
  Object? stored(TimerString? s) => s == null
      ? null
      : (
          s.toMap(),
          [
            for (final shot in s.shots)
              (
                shot.stringId,
                shot.index,
                shot.timeMs,
                shot.manual,
                shot.cycleIndex
              ),
          ],
        ).toString();

  Future<List<int?>> ids() async =>
      [for (final s in await db.listStrings()) s.id];

  test('a taken string is gone, with its shots, and comes back as it was',
      () async {
    final first = await db.insertString(run(1), historyCap: 0);
    final second = await db.insertString(
      TimerString(
        createdAt: DateTime(2026, 12, 22, 10, 2, 3, 456),
        drillMode: DrillMode.par,
        delayMode: DelayMode.fixed,
        delayUsedMs: 2500,
        pars: const [ParConfig(enabled: true, durationMs: 3000)],
        shots: [
          Shot(index: 0, timeMs: 812),
          Shot(index: 1, timeMs: 1391, manual: true),
          Shot(index: 2, timeMs: 640, cycleIndex: 2),
        ],
        label: 'Bill drill',
        notes: 'Grip slipped',
        penaltyMs: 2000,
        parRepeatCount: 2,
        parIntervalMs: 1500,
        source: StringSource.video,
        videoStartMs: 4321,
        videoDurationMs: 60000,
        videoRecordedAt: DateTime.utc(2026, 12, 20, 9, 30),
      ),
      historyCap: 0,
    );
    final third = await db.insertString(run(3), historyCap: 0);
    expect(await ids(), [third.id, second.id, first.id]);

    final taken = await db.takeString(second.id!);

    expect(stored(taken), stored(second));
    expect(await db.getString(second.id!), isNull);
    expect(await ids(), [third.id, first.id]);
    // The others keep their shots.
    expect(stored(await db.getString(first.id!)), stored(first));
    expect(stored(await db.getString(third.id!)), stored(third));

    await db.restoreString(taken!);

    expect(stored(await db.getString(second.id!)), stored(second));
    // Under its own id, so at its own place in the list.
    expect(await ids(), [third.id, second.id, first.id]);
    expect(stored(await db.getString(first.id!)), stored(first));
  });

  test('taking a string that is not there takes nothing', () async {
    final only = await db.insertString(run(1), historyCap: 0);

    expect(await db.takeString(only.id! + 1), isNull);
    expect(await ids(), [only.id]);
  });

  test('a string saved in between does not get the id of the taken one',
      () async {
    final first = await db.insertString(run(1), historyCap: 0);
    final taken = await db.takeString(first.id!);

    final later = await db.insertString(run(2), historyCap: 0);
    expect(later.id, isNot(first.id));
    await db.restoreString(taken!);

    expect(await ids(), [later.id, first.id]);
    expect(stored(await db.getString(first.id!)), stored(first));
    expect(stored(await db.getString(later.id!)), stored(later));
  });

  test('bringing a string back prunes nothing, the next new string does',
      () async {
    final oldest = await db.insertString(run(1), historyCap: 3);
    final second = await db.insertString(run(2), historyCap: 3);
    final third = await db.insertString(run(3), historyCap: 3);
    final taken = await db.takeString(oldest.id!);
    final fourth = await db.insertString(run(4), historyCap: 3);
    expect(await ids(), [fourth.id, third.id, second.id]);

    // One over the cap, and the oldest of all: pruned here, it would be
    // gone again at once.
    await db.restoreString(taken!);
    expect(await ids(), [fourth.id, third.id, second.id, oldest.id]);

    final fifth = await db.insertString(run(5), historyCap: 3);
    expect(await ids(), [fifth.id, fourth.id, third.id]);
  });

  test('a string that is there is not written over', () async {
    final only = await db.insertString(run(1), historyCap: 0);

    await expectLater(
      db.restoreString(only.copyWith(label: 'Twice')),
      throwsA(isA<DatabaseException>()),
    );
    expect(stored(await db.getString(only.id!)), stored(only));
  });
}
