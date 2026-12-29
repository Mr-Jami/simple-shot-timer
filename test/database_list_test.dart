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

/// The list behind History, read with all its shots at once, in the real
/// schema on the desktop through sqflite's FFI backend.
void main() {
  late Directory dir;
  late DatabaseService db;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('db_list_test');
    db = await DatabaseService.openAt(
      '${dir.path}/strings.db',
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  /// Saves a string of [minute] past ten with [shots], given as index and
  /// time.
  Future<int> save(int minute, List<(int, int)> shots) async {
    final saved = await db.insertString(
      TimerString(
        createdAt: DateTime(2026, 12, 28, 10, minute),
        drillMode: DrillMode.standard,
        delayMode: DelayMode.instant,
        delayUsedMs: 0,
        pars: const [],
        shots: [for (final (i, ms) in shots) Shot(index: i, timeMs: ms)],
      ),
      historyCap: 0,
    );
    return saved.id!;
  }

  /// The id of each string and the times of its shots.
  List<List<int>> read(List<TimerString> strings) => [
        for (final s in strings) [s.id!, for (final x in s.shots) x.timeMs],
      ];

  test('every string comes with its own shots, in the order they were fired',
      () async {
    final first = await save(1, [(2, 1700), (0, 900), (1, 1300)]);
    final none = await save(2, []);
    final last = await save(3, [(1, 1500), (0, 800)]);

    final listed = await db.listStrings();
    expect(read(listed), [
      [last, 800, 1500],
      [none],
      [first, 900, 1300, 1700],
    ]);
    // The same as when each is read by itself.
    for (final s in listed) {
      final alone = (await db.getString(s.id!))!;
      expect(s.toMap(), alone.toMap());
      expect([for (final x in s.shots) x.toMap()],
          [for (final x in alone.shots) x.toMap()]);
    }
  });

  test('a page has the shots of its own strings, also at the same time',
      () async {
    final ids = [
      for (var i = 0; i < 5; i++) await save(7, [(0, 1000 + i)]),
    ];
    expect(read(await db.listStrings(limit: 2)), [
      [ids[4], 1004],
      [ids[3], 1003],
    ]);
    expect(read(await db.listStrings(limit: 2, offset: 3)), [
      [ids[1], 1001],
      [ids[0], 1000],
    ]);
    expect(await db.listStrings(offset: 5), isEmpty);
  });

  test('a string deleted meanwhile is there with its shots, or not at all',
      () async {
    final ids = [
      for (var i = 0; i < 4; i++) await save(i, [(0, 1000 + i)]),
    ];
    final reading = db.listStrings();
    final deleting = db.deleteString(ids.first);
    for (final s in await reading) {
      expect(s.shots, hasLength(1), reason: 'string ${s.id}');
    }
    await deleting;
    expect(await db.listStrings(), hasLength(3));
  });
}
