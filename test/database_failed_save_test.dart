// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/services/database_service.dart';
import 'package:simple_shot_timer/utils/failures.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show sqfliteFfiInit;
// The SQLite that sqflite_common_ffi brings, without its plugin.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as sql;

/// sqflite's plugin as it is on Android and iOS, over a real SQLite.
///
/// It gives a transaction an id with BEGIN, and lets every call without
/// that id wait until a COMMIT or a ROLLBACK of it has worked. The plugin
/// for the desktop, which the other tests use, ends the transaction when
/// SQLite has, so it cannot show what this one does.
///
/// Android's own database class sits in between and counts the open
/// transactions as well. It does not notice either that SQLite has ended
/// one, takes a second BEGIN for a transaction inside the first, and counts
/// one down with a COMMIT or ROLLBACK also when that fails.
class _Plugin {
  final sql.Database db = sql.sqlite3.openInMemory();

  /// What Android says when the storage is full.
  static const _full = 'database or disk is full (code 13 SQLITE_FULL)';

  int _lastId = 0;
  int? _transaction;

  /// The calls so far, by their method.
  final calls = <String>[];

  /// The transactions Android takes for open.
  int open = 0;

  /// The statement that fails next, and works after that.
  String? failOnce;
  final _waiting = <void Function()>[];

  /// The storage is found to be full when SQLite writes the commit. One
  /// with nothing to write works.
  bool failCommits = false;
  bool _wrote = false;

  /// Takes no page more than the database has: SQLite's own error for a
  /// full storage, in the middle of a transaction.
  set full(bool full) => db.execute('PRAGMA max_page_count = '
      '${full ? db.select('PRAGMA page_count').single.values.single : 1 << 30}');

  Future<Object?> call(MethodCall call) async {
    if (call.method == 'getDatabasesPath') return '.';
    if (call.method == 'openDatabase') return {'id': 1};
    if (call.method == 'options' || call.method == 'closeDatabase') return null;
    calls.add(call.method);
    final arguments = call.arguments as Map;
    final id = arguments['transactionId'] as int?;
    if (_transaction != null && id != _transaction && id != -1) {
      final free = Completer<void>();
      _waiting.add(free.complete);
      await free.future;
    }
    try {
      return _run(call.method, arguments);
    } on sql.SqliteException catch (e) {
      throw PlatformException(
        code: 'sqlite_error',
        message: e.resultCode == 13 ? _full : '$e (code ${e.resultCode})',
      );
    }
  }

  Object? _run(String method, Map arguments) {
    if (method == 'batch') {
      return [
        for (final step in arguments['operations'] as List)
          {'result': _run((step as Map)['method'] as String, step)},
      ];
    }
    final text = arguments['sql'] as String;
    final values = [...?arguments['arguments'] as List?];
    final change = arguments['inTransaction'] as bool?;
    switch (method) {
      case 'query':
        final rows = db.select(text, values);
        return {'columns': rows.columnNames, 'rows': rows.rows};
      case 'insert':
        db.execute(text, values);
        _wrote = true;
        return db.lastInsertRowId;
      case 'update':
        db.execute(text, values);
        _wrote = true;
        return db.updatedRows;
      case 'execute':
        if (text == failOnce) {
          failOnce = null;
          throw PlatformException(code: 'sqlite_error', message: _full);
        }
        final wrote = _wrote;
        if (change != null) _wrote = false;
        if (change == false && open == 0) {
          throw PlatformException(
            code: 'sqlite_error',
            message: 'there is no current transaction',
          );
        }
        final inner = change != null && open > (change ? 0 : 1);
        if (change != null) open += change ? 1 : -1;
        if (text == 'COMMIT' && wrote && failCommits) {
          // SQLite rolls back what it could not commit.
          db.execute('ROLLBACK');
          throw PlatformException(code: 'sqlite_error', message: _full);
        }
        if (!inner) db.execute(text, values);
        if (change == true &&
            arguments.containsKey('transactionId') &&
            arguments['transactionId'] == null) {
          return {'transactionId': _transaction = ++_lastId};
        }
        if (change == false) {
          _transaction = null;
          for (final free in _waiting) {
            free();
          }
          _waiting.clear();
        }
        return null;
    }
    throw UnimplementedError(method);
  }
}

/// Issue #120: a save that fails can be tried again. That takes a database
/// that still answers after it, also when the phone's storage is full.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.tekartik.sqflite');

  late _Plugin plugin;
  late DatabaseService db;

  setUp(() async {
    sqfliteFfiInit();
    plugin = _Plugin();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, plugin.call);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      plugin.db.dispose();
    });
    db = await DatabaseService.openAt(
      'test.db',
      factory: databaseFactorySqflitePlugin,
    );
    addTearDown(db.close);
  });

  TimerString string({String? notes, List<int> shots = const [1000]}) =>
      TimerString(
        createdAt: DateTime(2026, 12, 25, 10),
        drillMode: DrillMode.standard,
        delayMode: DelayMode.instant,
        delayUsedMs: 0,
        pars: const [],
        notes: notes,
        shots: [
          for (final (i, ms) in shots.indexed) Shot(index: i, timeMs: ms),
        ],
      );

  /// Answers in time, or the test says so: nothing here may hang.
  Future<T> soon<T>(Future<T> call) => call.timeout(const Duration(seconds: 2));

  for (final (stage, setFull) in [
    ('while it writes', (_Plugin p, bool full) => p.full = full),
    ('when it commits', (_Plugin p, bool full) => p.failCommits = full),
  ]) {
    test('full $stage: it says so, and the next save works', () async {
      final kept = await soon(db.insertString(string(), historyCap: 500));

      setFull(plugin, true);
      for (var i = 0; i < 2; i++) {
        await expectLater(
          soon(db.insertString(string(notes: 'x' * 100000), historyCap: 500)),
          throwsA(predicate<Object>(isStorageFull, 'a full storage')),
        );
      }
      expect(await soon(db.countStrings()), 1);

      setFull(plugin, false);
      final saved = await soon(db.insertString(
        string(notes: 'x' * 100000, shots: [800, 1200]),
        historyCap: 500,
      ));
      expect([for (final s in saved.shots) s.timeMs], [800, 1200]);
      final held = await soon(db.listStrings());
      expect([for (final s in held) s.id], [saved.id, kept.id]);
      expect(plugin.db.autocommit, isTrue, reason: 'no transaction is open');
      expect(plugin.open, 0);
    });
  }

  test('full before it writes: it says so, and the next save works', () async {
    plugin.failOnce = 'BEGIN IMMEDIATE';
    await expectLater(
      soon(db.insertString(string(), historyCap: 500)),
      throwsA(predicate<Object>(isStorageFull, 'a full storage')),
    );
    await soon(db.insertString(string(), historyCap: 500));
    expect(await soon(db.countStrings()), 1);
  });

  test('a string that is saved is not reported as failed', () async {
    // The transaction that is only opened for sqflite to end.
    plugin.failOnce = 'BEGIN';
    final saved = await soon(db.insertString(string(), historyCap: 500));
    expect(plugin.failOnce, isNull);
    expect((await soon(db.listStrings())).single.id, saved.id);
    await soon(db.insertString(string(), historyCap: 500));
    expect(await soon(db.countStrings()), 2);
  });

  test('the saved strings are read in one call, not one for each', () async {
    for (var i = 0; i < 5; i++) {
      await db.insertString(string(shots: [900 + i, 1200]), historyCap: 500);
    }
    plugin.calls.clear();
    final held = await soon(db.listStrings());
    expect([for (final s in held) s.shots.first.timeMs],
        [904, 903, 902, 901, 900]);
    // Outside a transaction, so that it can't meet a full storage's.
    expect(plugin.calls, ['batch']);
  });

  test('a shot is added to the shots the string has by then', () async {
    final other = await db.insertString(string(), historyCap: 500);
    final run = await db.insertString(
      string(shots: [1000, 2000]),
      historyCap: 500,
    );
    List<Object> held(List<Shot> shots) => [
          for (final s in shots) (s.stringId, s.index, s.cycleIndex, s.timeMs),
        ];
    // Changed in Review.
    await db.replaceShots(run.id!, [
      Shot(index: 0, timeMs: 1500),
      Shot(index: 1, timeMs: 400, cycleIndex: 2),
    ]);

    final late = [Shot(index: 9, timeMs: 1700, manual: true)];
    plugin.failCommits = true;
    await expectLater(
      soon(db.addShots(run.id!, late)),
      throwsA(predicate<Object>(isStorageFull, 'a full storage')),
    );
    expect((await soon(db.getString(run.id!)))!.shots, hasLength(2));

    plugin.failCommits = false;
    final all = await soon(db.addShots(run.id!, late));
    expect(held(all), [
      (run.id, 0, 1, 1500),
      (run.id, 1, 1, 1700),
      (run.id, 2, 2, 400),
    ]);
    expect([for (final s in all) s.manual], [false, true, false]);
    expect(held((await db.getString(run.id!))!.shots), held(all));
    expect(held((await db.getString(other.id!))!.shots), held(other.shots));
  });

  test('any other error leaves nothing behind either', () async {
    await expectLater(
      soon(db.restoreString(string().copyWith(id: 7, shots: [
        Shot(id: 1, stringId: 7, index: 0, timeMs: 1),
      ]))),
      completes,
    );
    // The same id once more.
    await expectLater(
      soon(db.restoreString(string().copyWith(id: 7))),
      throwsA(isA<DatabaseException>()),
    );
    expect(await soon(db.countStrings()), 1);
    expect(plugin.db.autocommit, isTrue);
    expect(plugin.open, 0);
  });
}
