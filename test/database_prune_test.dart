// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Issue #123: "Keep most recent" set below the number of saved strings
/// deletes the oldest at once. What that rests on, in the real schema, run
/// on the desktop through sqflite's FFI backend.
void main() {
  late Directory dir;
  late DatabaseService db;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('db_prune_test');
    db = await DatabaseService.openAt(
      '${dir.path}/strings.db',
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  /// Saves a string of [minute] past ten with two shots, pruning nothing.
  Future<TimerString> save(int minute) => db.insertString(
        TimerString(
          createdAt: DateTime(2026, 12, 22, 10, minute),
          drillMode: DrillMode.standard,
          delayMode: DelayMode.instant,
          delayUsedMs: 0,
          pars: const [],
          shots: [
            Shot(index: 0, timeMs: 900 + minute),
            Shot(index: 1, timeMs: 1400 + minute),
          ],
        ),
        historyCap: 0,
      );

  /// The saved strings, newest first.
  Future<List<int?>> ids() async =>
      [for (final s in await db.listStrings()) s.id];

  /// How many shots the database holds, whoever they belong to.
  Future<int> shotRows() async {
    final raw = await databaseFactoryFfi.openDatabase('${dir.path}/strings.db');
    final rows = await raw.rawQuery('SELECT COUNT(*) AS c FROM shots');
    return rows.first['c']! as int;
  }

  test('the saved strings are counted, however many History would list',
      () async {
    expect(await db.countStrings(), 0);
    for (var minute = 1; minute <= 5; minute++) {
      await save(minute);
    }

    expect(await db.countStrings(), 5);
    // A list reaches as far as it is asked to; the count does not care.
    expect(await db.listStrings(limit: 2), hasLength(2));
  });

  test('a prune deletes the oldest strings, down to the number to keep',
      () async {
    // Saved out of order: the oldest is told by its time, not by its id.
    final third = await save(3);
    final first = await save(1);
    final fifth = await save(5);
    final second = await save(2);
    final fourth = await save(4);
    expect(await ids(), [fifth.id, fourth.id, third.id, second.id, first.id]);

    await db.pruneToCap(3);

    expect(await ids(), [fifth.id, fourth.id, third.id]);
    expect(await db.countStrings(), 3);
    expect(await db.getString(first.id!), isNull);
    expect(await db.getString(second.id!), isNull);
    // The strings that stay keep their shots, the others take theirs along.
    expect((await db.getString(third.id!))!.shots.map((s) => s.timeMs),
        [903, 1403]);
    expect(await shotRows(), 6);
  });

  test('strings of the same moment go in the order they were saved', () async {
    final a = await save(1);
    final b = await save(1);
    final c = await save(1);

    await db.pruneToCap(1);

    expect(await ids(), [c.id]);
    expect(await db.getString(a.id!), isNull);
    expect(await db.getString(b.id!), isNull);
  });

  test('with room for every string a prune deletes nothing', () async {
    final first = await save(1);
    final second = await save(2);
    final third = await save(3);

    await db.pruneToCap(3);
    await db.pruneToCap(50);
    // No number to keep: no limit.
    await db.pruneToCap(0);

    expect(await ids(), [third.id, second.id, first.id]);
    expect(await shotRows(), 6);
  });
}
