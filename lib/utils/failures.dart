// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

/// Writes what went wrong to the phone's log, for a bug report. A screen
/// says in the user's language what did not work and what to do, never with
/// the text of [error] (issue #120).
void logFailure(String what, Object error, StackTrace stack) =>
    debugPrintStack(label: '$what failed: $error', stackTrace: stack);

/// Logs what a provider failed with, such as a read of the history. The
/// screen that shows the provider only knows that it failed.
class LogProviderFailures extends ProviderObserver {
  const LogProviderFailures();

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) =>
      logFailure(provider.name ?? '${provider.runtimeType}', error, stackTrace);
}

/// "No space left on device", on Android and iOS alike.
const _noSpaceErrno = 28;

/// SQLite's SQLITE_FULL: "database or disk is full".
const _sqliteFull = 13;

/// Whether [error] says that the phone's storage is full: the one cause of
/// a failed write that the user can do something about.
bool isStorageFull(Object error) {
  if (error is FileSystemException) {
    return error.osError?.errorCode == _noSpaceErrno;
  }
  if (error is! DatabaseException) return false;
  try {
    return error.getResultCode() == _sqliteFull;
  } catch (_) {
    // It reads the code from the error's message, and throws without one.
    return false;
  }
}
