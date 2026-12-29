// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/failures.dart';
// The messages of Android and iOS are read in the class behind the interface.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:sqflite_common/src/exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Issue #120: what the app makes of an error before it says anything.
void main() {
  group('isStorageFull', () {
    test('knows the error of a real database that is full', () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await db.execute('CREATE TABLE t (x TEXT)');
      await db.execute('PRAGMA max_page_count = 3');
      Object? error;
      try {
        await db.insert('t', {'x': 'x' * 100000});
      } catch (e) {
        error = e;
      }
      expect(error, isA<DatabaseException>());
      expect(isStorageFull(error!), isTrue);
    });

    test('knows what Android and iOS say', () {
      for (final message in [
        'database or disk is full (code 13 SQLITE_FULL)',
        'Error Domain=FMDatabase Code=13 "database or disk is full"',
      ]) {
        expect(isStorageFull(SqfliteDatabaseException(message, null)), isTrue);
      }
    });

    test('knows a file that could not be written for it', () {
      const full = FileSystemException('write', 'x', OSError('', 28));
      const missing = FileSystemException('write', 'x', OSError('', 2));
      expect(isStorageFull(full), isTrue);
      expect(isStorageFull(missing), isFalse);
      expect(isStorageFull(const FileSystemException('write')), isFalse);
    });

    test('takes an error that says nothing, and does not throw', () {
      expect(isStorageFull(SqfliteDatabaseException(null, null)), isFalse);
    });

    test('is not any other error', () {
      final locked =
          SqfliteDatabaseException('database is locked (code 5)', null);
      expect(isStorageFull(locked), isFalse);
      expect(isStorageFull(SqfliteDatabaseException('odd', null)), isFalse);
      expect(isStorageFull(StateError('disk full')), isFalse);
    });
  });

  test('a provider that fails is logged with its error', () async {
    final lines = <String>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add('$message');
    addTearDown(() => debugPrint = original);
    final failing = FutureProvider<int>(
      (ref) async => throw const FormatException('row 7'),
      name: 'History',
    );
    final container =
        ProviderContainer(observers: const [LogProviderFailures()]);
    addTearDown(container.dispose);

    await expectLater(container.read(failing.future), throwsFormatException);

    final said = lines.where((l) => l.contains('row 7')).single;
    expect(said, startsWith('History failed: '));
  });
}
