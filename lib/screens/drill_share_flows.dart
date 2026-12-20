// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../models/drill_code.dart';
import '../models/drill_link.dart';
import '../models/drill_playlist.dart';
import '../models/shared_item.dart';
import '../models/shared_item_labels.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_inbox_provider.dart';
import '../providers/providers.dart';
import '../providers/settings_provider.dart';
import '../widgets/import_code_dialog.dart';
import '../widgets/share_code_sheet.dart';
import 'custom_drill_flows.dart';

// User flows for passing drills and playlists on (issue #92), under the
// rules of custom_drill_flows.dart: each flow reads its providers before
// the first await.

/// Shows [drill] as a QR code and a link to send.
Future<void> shareDrill(
  BuildContext context,
  WidgetRef ref,
  CustomDrill drill,
) {
  return _share(
    context,
    ref,
    title: context.tr('share.drillTitle'),
    item: SharedDrill.of(drill),
  );
}

/// Shows [playlist] with its notes and the drills it runs as a QR code and
/// a link to send. A playlist with nothing to run has nothing to share.
Future<void> sharePlaylist(
  BuildContext context,
  WidgetRef ref,
  DrillPlaylist playlist,
) {
  final shared = SharedPlaylist.of(playlist, ref.read(customDrillsProvider));
  if (shared.drills.isEmpty) {
    showSnack(context, context.tr('share.playlistEmpty'));
    return Future.value();
  }
  return _share(
    context,
    ref,
    title: context.tr('share.playlistTitle'),
    item: shared,
  );
}

Future<void> _share(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required SharedItem item,
}) {
  final share = ref.read(shareTextProvider);
  final code = DrillCode.encode(item);
  if (code == null) {
    showSnack(context, context.tr('share.cannotShare'));
    return Future.value();
  }
  final link = DrillLink.forCode(code);
  return showShareCodeSheet(
    context,
    title: title,
    name: item.name,
    summary: item.summary(context),
    notes: switch (item) {
      SharedPlaylist(:final notes) => notes,
      SharedDrill() => '',
    },
    link: link,
    // The link alone: nothing in front of it that a chat app could glue to
    // it, and a subject for the apps that have one (mail).
    onShare: (origin) => share(link, subject: item.name, origin: origin),
  );
}

/// Asks for a link or code and, once it reads as a drill or a playlist,
/// puts it in the inbox, which shows the preview. Saving happens there.
Future<void> importFromText(BuildContext context, WidgetRef ref) async {
  final inbox = ref.read(drillInboxProvider.notifier);
  final sensitivity = ref.read(settingsProvider).sensitivityPercent;
  final invalid = context.tr('import.invalidInline');
  final newer = context.tr('import.newerInline');

  DrillCodeResult read(String text) {
    final code = DrillLink.codeOfPasted(text);
    return code == null
        ? const DrillCodeInvalid()
        : DrillCode.decode(code, sensitivityPercent: sensitivity);
  }

  final text = await showImportCodeDialog(
    context,
    check: (text) => switch (read(text)) {
      DrillCodeValid() => null,
      DrillCodeInvalid() => invalid,
      DrillCodeNewer() => newer,
    },
  );
  final code = text == null ? null : DrillLink.codeOfPasted(text);
  if (code != null) inbox.receiveCode(code);
}
