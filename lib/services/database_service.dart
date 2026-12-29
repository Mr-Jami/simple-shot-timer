// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/shot.dart';
import '../models/timer_string.dart';
import 'timer_ports.dart';
import 'video/video_string_store.dart';

class DatabaseService implements StringStore, VideoStringStore {
  DatabaseService._(this._db);

  final Database _db;

  static const int schemaVersion = 4;

  static Future<DatabaseService> open() async {
    final dir = await getApplicationDocumentsDirectory();
    return openAt(p.join(dir.path, 'simple_shot_timer.db'));
  }

  /// Opens (creating or upgrading) the database at [path]. Tests pass an
  /// FFI [factory] to run the real schema and migrations on the desktop.
  static Future<DatabaseService> openAt(
    String path, {
    DatabaseFactory? factory,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _createSchema,
        onUpgrade: _onUpgrade,
      ),
    );
    return DatabaseService._(db);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE strings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        drill_mode TEXT NOT NULL,
        delay_mode TEXT NOT NULL,
        delay_used_ms INTEGER NOT NULL,
        pars_json TEXT,
        label TEXT,
        notes TEXT,
        penalty_ms INTEGER NOT NULL DEFAULT 0,
        par_repeat_count INTEGER,
        par_interval_ms INTEGER,
        source TEXT NOT NULL DEFAULT 'live',
        video_start_ms INTEGER,
        video_duration_ms INTEGER,
        video_recorded_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE shots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        string_id INTEGER NOT NULL,
        idx INTEGER NOT NULL,
        time_ms INTEGER NOT NULL,
        manual INTEGER NOT NULL DEFAULT 0,
        cycle_index INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY(string_id) REFERENCES strings(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_shots_string ON shots(string_id, idx)',
    );
    await db.execute(
      'CREATE INDEX idx_strings_created ON strings(created_at DESC)',
    );
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Per-cycle shot tagging for par-repeat runs (issue #5). Existing rows
      // default to cycle 1 since the old schema couldn't differentiate.
      await _addColumn(db, 'shots', 'cycle_index', 'INTEGER NOT NULL DEFAULT 1');
    }
    if (oldVersion < 3) {
      // Capture the full par config per run (issue #6). Existing rows stay
      // NULL — they're rendered without the new chips in the review header.
      await _addColumn(db, 'strings', 'par_repeat_count', 'INTEGER');
      await _addColumn(db, 'strings', 'par_interval_ms', 'INTEGER');
    }
    if (oldVersion < 4) {
      // Strings made from a video. The clip itself is never stored: keep where
      // START sits in it, its length and its recording date, to recognise it
      // when it is chosen again. Existing rows are live strings.
      await _addColumn(db, 'strings', 'source', "TEXT NOT NULL DEFAULT 'live'");
      await _addColumn(db, 'strings', 'video_start_ms', 'INTEGER');
      await _addColumn(db, 'strings', 'video_duration_ms', 'INTEGER');
      await _addColumn(db, 'strings', 'video_recorded_at', 'TEXT');
    }
  }

  /// Adds [column] unless [table] has it already: an older build (a tester
  /// going back from TestFlight to the store version) sets the version
  /// back without dropping the columns, and the upgrade then runs again.
  static Future<void> _addColumn(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.any((c) => c['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  /// Runs [action] in a transaction: all of it is saved, or nothing.
  ///
  /// Use this and not [Database.transaction], which does not get over a full
  /// storage. SQLite ends the transaction itself then, in the middle of
  /// [action] or at its COMMIT. sqflite on the phone takes only a COMMIT or
  /// ROLLBACK that works for the end of one, so every later call waited for
  /// ever, and its failed ROLLBACK hid the error that says "full". So the
  /// transaction is ended here, and sqflite is given an empty one to end.
  ///
  /// Fixed in sqflite 2.4.5, which needs Flutter 3.44: with that,
  /// [Database.transaction] does.
  Future<T> _transaction<T>(Future<T> Function(Transaction txn) action) async {
    T Function()? outcome;
    try {
      await _db.transaction((txn) async {
        try {
          final result = await action(txn);
          await txn.execute('COMMIT');
          outcome = () => result;
        } catch (error, stack) {
          outcome = () => Error.throwWithStackTrace(error, stack);
          try {
            await txn.execute('ROLLBACK');
          } catch (_) {
            // SQLite has done it already.
          }
        }
        await txn.execute('BEGIN');
      });
    } catch (_) {
      // Once [action] is saved or has failed, nothing after it counts: a
      // string that is saved must not be reported as failed, or the next
      // try would save it twice.
      if (outcome == null) rethrow;
    }
    return outcome!();
  }

  @override
  Future<TimerString> insertString(TimerString s, {required int historyCap}) async {
    return _transaction((txn) async {
      final id = await txn.insert('strings', s.toMap()..remove('id'));
      for (final shot in s.shots) {
        await txn.insert('shots', shot.copyWith(stringId: id).toMap()..remove('id'));
      }
      await _pruneToCap(txn, historyCap);
      final updatedShots = await _readShots(txn, id);
      final row = (await txn.query('strings', where: 'id = ?', whereArgs: [id])).first;
      return TimerString.fromMap(row, shots: updatedShots);
    });
  }

  @override
  Future<void> updateStringMeta(
    int id, {
    String? label,
    String? notes,
    int? penaltyMs,
  }) async {
    final updates = <String, Object?>{};
    if (label != null) updates['label'] = label;
    if (notes != null) updates['notes'] = notes;
    if (penaltyMs != null) updates['penalty_ms'] = penaltyMs;
    if (updates.isEmpty) return;
    await _db.update('strings', updates, where: 'id = ?', whereArgs: [id]);
  }

  /// The saved strings with their shots, newest first.
  ///
  /// One call to the database for all of them, not one for each string: 200
  /// strings took ten times as long that way. As a batch, so that nothing is
  /// written between the two reads. Not [Batch.commit]: it is a
  /// [Database.transaction] (see [_transaction]).
  Future<List<TimerString>> listStrings({int limit = 200, int offset = 0}) async {
    const page = 'ORDER BY created_at DESC, id DESC LIMIT ? OFFSET ?';
    final batch = _db.batch()
      ..rawQuery('SELECT * FROM strings $page', [limit, offset])
      ..rawQuery(
        'SELECT * FROM shots WHERE string_id IN (SELECT id FROM strings $page) '
        'ORDER BY string_id, idx',
        [limit, offset],
      );
    final [strings, shots] = [
      for (final rows in await batch.apply())
        (rows! as List).cast<Map<String, Object?>>(),
    ];
    final shotsOf = <int, List<Shot>>{};
    for (final row in shots) {
      (shotsOf[row['string_id']! as int] ??= []).add(Shot.fromMap(row));
    }
    return [
      for (final row in strings)
        TimerString.fromMap(row, shots: shotsOf[row['id']] ?? []),
    ];
  }

  Future<TimerString?> getString(int id) async {
    final rows = await _db.query('strings', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final shots = await _readShots(_db, id);
    return TimerString.fromMap(rows.first, shots: shots);
  }

  Future<int> countStrings() async {
    final result = await _db.rawQuery('SELECT COUNT(*) AS c FROM strings');
    return (result.first['c'] as int?) ?? 0;
  }

  @override
  Future<void> updateVideoString(TimerString s) async {
    final id = s.id!;
    await _transaction((txn) async {
      await txn.update(
        'strings',
        {
          'label': s.label,
          'notes': s.notes,
          'penalty_ms': s.penaltyMs,
          'video_start_ms': s.videoStartMs,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.delete('shots', where: 'string_id = ?', whereArgs: [id]);
      for (final shot in s.shots) {
        await txn.insert('shots', shot.copyWith(stringId: id).toMap()..remove('id'));
      }
    });
  }

  @override
  Future<void> deleteString(int id) async {
    await _db.delete('strings', where: 'id = ?', whereArgs: [id]);
  }

  /// Deletes the string [id] and answers with what the database held of
  /// it, shots included, or with null if there is no such string. Read and
  /// deleted in one step: what [restoreString] gets is the string as it
  /// last was, not a copy some list has kept.
  Future<TimerString?> takeString(int id) {
    return _transaction((txn) async {
      final rows = await txn.query('strings', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return null;
      final shots = await _readShots(txn, id);
      await txn.delete('strings', where: 'id = ?', whereArgs: [id]);
      return TimerString.fromMap(rows.first, shots: shots);
    });
  }

  /// Puts a string from [takeString] back, under its own id and with its
  /// shots (Undo). An id is never given twice, so its place is still free.
  ///
  /// Nothing is pruned for it, unlike in [insertString]: the string may be
  /// the oldest one, and would go again at once. The next new string brings
  /// the history back under its cap.
  Future<void> restoreString(TimerString s) async {
    await _transaction((txn) async {
      await txn.insert('strings', s.toMap());
      for (final shot in s.shots) {
        await txn.insert(
          'shots',
          shot.copyWith(stringId: s.id).toMap()..remove('id'),
        );
      }
    });
  }

  Future<void> deleteAll() async {
    await _db.delete('strings');
  }

  @override
  Future<void> replaceShots(int stringId, List<Shot> shots) =>
      _transaction((txn) => _writeShots(txn, stringId, shots));

  /// Adds [added] to the shots the string [stringId] holds by now, each at
  /// its place by cycle and time, and answers with all of them. For whoever
  /// may not know the latest shots of the string, and must not write older
  /// ones over them.
  @override
  Future<List<Shot>> addShots(int stringId, List<Shot> added) {
    return _transaction((txn) async {
      final held = await _readShots(txn, stringId);
      await _writeShots(txn, stringId, orderedShots([...held, ...added]));
      return _readShots(txn, stringId);
    });
  }

  Future<void> _writeShots(
    Transaction txn,
    int stringId,
    List<Shot> shots,
  ) async {
    await txn.delete('shots', where: 'string_id = ?', whereArgs: [stringId]);
    for (final shot in shots) {
      await txn.insert(
        'shots',
        shot.copyWith(stringId: stringId).toMap()..remove('id'),
      );
    }
  }

  Future<void> pruneToCap(int historyCap) =>
      _transaction((txn) => _pruneToCap(txn, historyCap));

  Future<List<Shot>> _readShots(DatabaseExecutor exec, int stringId) async {
    final rows = await exec.query(
      'shots',
      where: 'string_id = ?',
      whereArgs: [stringId],
      orderBy: 'idx ASC',
    );
    return rows.map(Shot.fromMap).toList();
  }

  Future<void> _pruneToCap(DatabaseExecutor exec, int historyCap) async {
    if (historyCap <= 0) return;
    final result = await exec.rawQuery('SELECT COUNT(*) AS c FROM strings');
    final count = (result.first['c'] as int?) ?? 0;
    if (count <= historyCap) return;
    final overflow = count - historyCap;
    // Delete the oldest N rows. ORDER BY created_at ASC, id ASC.
    await exec.rawDelete('''
      DELETE FROM strings
      WHERE id IN (
        SELECT id FROM strings
        ORDER BY created_at ASC, id ASC
        LIMIT ?
      )
    ''', [overflow]);
  }

  Future<void> close() => _db.close();
}
