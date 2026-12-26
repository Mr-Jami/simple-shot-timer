// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_playlists_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/confirm_dialog.dart';
import 'drill_editor_screen.dart';

// User flows around custom drills (issue #24), kept apart from the Drills
// tab so any future entry point behaves identically. Each flow reads its
// notifiers before the first await,
// and a flow that uses the context after a dialog checks `mounted` first.

/// Opens the drill editor on a new drill (issue #107) and stores what its
/// Save hands back at the end of the list. Answers with the drill, or null
/// if the editor was closed without saving.
///
/// The new drill starts from the current settings, which stay as they are:
/// the timer runs what it ran before.
///
/// [forPlaylist] is for a drill made from a playlist's Add drill sheet.
/// Only a drill with a last beep can go into a playlist, so Standard can't
/// be picked there, and settings that hold a Standard drill start the new
/// one as a Par drill. The sheet shows the drill once it is added, so
/// nothing is said in a snack bar, which would come up behind the sheet.
Future<CustomDrill?> createDrill(
  BuildContext context,
  WidgetRef ref, {
  bool forPlaylist = false,
}) async {
  final drills = ref.read(customDrillsProvider.notifier);
  final settings = DrillConfig.fromSettings(ref.read(settingsProvider));
  final draft = await _openEditor(
    context,
    DrillEditorScreen(
      title: context.tr('drills.new'),
      initialConfig: forPlaylist && settings.drillMode == DrillMode.standard
          ? settings.copyWith(drillMode: DrillMode.par)
          : settings,
      nameTaken: (name) => drills.findByName(name) != null,
      standardAllowed: !forPlaylist,
    ),
  );
  if (draft == null) return null;
  final drill = await drills.add(draft.name, draft.config);
  if (drill != null && !forPlaylist && context.mounted) {
    showSnack(
      context,
      context.tr('drills.savedSnack', args: {'name': drill.name}),
    );
  }
  return drill;
}

/// Opens [drill] in the drill editor (issue #107) and stores what its Save
/// hands back: the name, the configuration or both. The drill keeps its
/// place in the list and in its playlists.
///
/// The settings are not changed, also not when [drill] is the one they
/// hold: with other values it then stops being the active drill, until the
/// settings hold those too, as they do once it is applied again.
/// The editor offers the other direction, taking over what the settings
/// hold, which is how a sensitivity found by Auto-configure gets into a
/// saved drill.
///
/// An edit after which the drill's playlists skip it asks first (issue
/// #131).
Future<void> editDrill(
  BuildContext context,
  WidgetRef ref,
  CustomDrill drill,
) async {
  final drills = ref.read(customDrillsProvider.notifier);
  final playlists = ref.read(drillPlaylistsProvider.notifier);
  final draft = await _openEditor(
    context,
    DrillEditorScreen(
      title: context.tr('drills.editTitle'),
      initialName: drill.name,
      initialConfig: drill.config,
      nameTaken: (name) => drills.findByName(name, excludeId: drill.id) != null,
      confirmSave: (context, config) async {
        if (!drill.config.hasLastBeep || config.hasLastBeep) return true;
        // Counted at Save: a playlist someone shared can be added while the
        // editor is open.
        final count = playlists.countWith(drill.id);
        return count == 0 || await _confirmSkipped(context, count);
      },
      // As they are now. Nothing changes them while the editor is open: it
      // covers the tabs and every control that writes a setting.
      currentSettings: DrillConfig.fromSettings(ref.read(settingsProvider)),
    ),
  );
  // Saved as it was: nothing to store, and nothing was updated.
  if (draft == null ||
      (draft.name == drill.name && draft.config == drill.config)) {
    return;
  }
  await drills.edit(drill.id, name: draft.name, config: draft.config);
  if (!context.mounted) return;
  showSnack(
    context,
    context.tr('drills.updatedSnack', args: {'name': draft.name}),
  );
}

/// Asks whether to save a drill as a Standard drill, which the [count]
/// playlists it is in then skip.
Future<bool> _confirmSkipped(BuildContext context, int count) => confirmDialog(
      context,
      title: context.tr('drills.saveStandardTitle'),
      body: context.tr('drills.saveStandardBody', args: {'count': count}),
      confirmLabel: context.tr('common.save'),
      cancelLabel: context.tr('common.keepEditing'),
    );

/// Pushes [editor] and answers with what its Save handed back.
Future<DrillDraft?> _openEditor(
  BuildContext context,
  DrillEditorScreen editor,
) =>
    Navigator.of(context).push(
      MaterialPageRoute<DrillDraft>(
        // A page to finish or to close, not one step deeper into the tab:
        // it gets a close button where Back would be.
        fullscreenDialog: true,
        builder: (_) => editor,
      ),
    );

/// Loads [drill] into the settings and says so. Only the drill fields
/// change, the sensitivity among them; the timer picks them up at the next
/// start.
Future<void> applyDrill(
  BuildContext context,
  WidgetRef ref,
  CustomDrill drill,
) async {
  await ref.read(settingsProvider.notifier).applyDrill(drill);
  if (!context.mounted) return;
  showSnack(
    context,
    context.tr('drills.appliedSnack', args: {'name': drill.name}),
  );
}

/// Deletes [drill] after confirmation. Unlike history rows, drills are
/// user-authored and worth a confirmation step. A drill that playlists run
/// leaves them too, and the question says so.
Future<void> deleteDrill(
  BuildContext context,
  WidgetRef ref,
  CustomDrill drill,
) async {
  final drills = ref.read(customDrillsProvider.notifier);
  final inPlaylists =
      ref.read(drillPlaylistsProvider.notifier).countWith(drill.id) > 0;
  final confirmed = await confirmDialog(
    context,
    title: context.tr('drills.deleteTitle'),
    body: context.tr(
      inPlaylists ? 'drills.deleteBodyInPlaylists' : 'drills.deleteBody',
      args: {'name': drill.name},
    ),
    confirmLabel: context.tr('common.delete'),
  );
  if (!confirmed) return;
  await drills.delete(drill.id);
}

/// Says [text] in a snack bar: what a flow has just done.
void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
