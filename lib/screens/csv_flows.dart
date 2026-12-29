// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../services/export_service.dart';
import '../utils/failures.dart';

/// Has [write] make a CSV file and opens the share sheet for it, hung on
/// the button that [buttonContext] belongs to. Says so when either fails.
Future<void> shareCsv(
  BuildContext buttonContext, {
  required String subject,
  required Future<File> Function(ExportService exporter) write,
}) async {
  final box = buttonContext.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(Offset.zero) & box.size;
  try {
    final exporter = ExportService();
    final file = await write(exporter);
    if (!buttonContext.mounted) return;
    await exporter.share(file, subject: subject, sharePositionOrigin: origin);
  } catch (error, stack) {
    logFailure('Sharing a CSV file', error, stack);
    if (!buttonContext.mounted) return;
    ScaffoldMessenger.of(buttonContext).showSnackBar(SnackBar(
      content: Text(buttonContext.tr(
          isStorageFull(error) ? 'errors.storageFull' : 'errors.csvFailed')),
    ));
  }
}
