// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_code.dart';
import '../models/drill_import.dart';
import '../models/shared_item.dart';
import '../models/shared_item_labels.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_import_provider.dart';
import '../providers/drill_inbox_provider.dart';
import '../providers/drill_playlists_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/labelled_text.dart';
import '../widgets/sheet_scroll.dart';

/// The preview of a shared drill or playlist (issue #92): what the code in
/// the inbox holds, and one button that adds it. Until that button is
/// tapped nothing is saved, and it adds only: no setting changes, nothing
/// saved is replaced and nothing starts.
///
/// The sheet shows whatever is in the inbox. A newer code that comes in
/// while it is open takes the older one's place in the same sheet, and
/// closing the sheet by any way turns down what it showed. For a moment
/// after such a change the button that adds is off, so a tap on its way to
/// the old content cannot add the new one unseen.
///
/// The name comes from a stranger, and so do the notes of a playlist (issue
/// #108). Each stands in a labelled field as plain text ([LabelledText]),
/// never as the heading and never on a button, so it cannot pose as
/// something the app says.
class DrillImportSheet extends ConsumerStatefulWidget {
  const DrillImportSheet({
    super.key,
    required this.onSaved,
    required this.onFailed,
  });

  /// Called with what was saved, after the sheet has closed.
  final void Function(ImportPlan saved) onSaved;

  /// Called when it could not be saved, after the sheet has closed.
  final VoidCallback onFailed;

  @override
  ConsumerState<DrillImportSheet> createState() => _DrillImportSheetState();
}

class _DrillImportSheetState extends ConsumerState<DrillImportSheet> {
  /// How long the button that adds stays off after the content changed.
  static const _settleTime = Duration(milliseconds: 700);

  /// The code the sheet shows. Kept once the inbox is empty again, so the
  /// sheet slides away with its content still on it.
  String? _shown;

  /// Runs while the content has just changed.
  Timer? _settling;

  /// Set once the button that adds was tapped: what it adds. The sheet
  /// slides away as it was then. Compared with what is saved by now, it
  /// would say "already saved" about its own drill (issue #160).
  ImportPlan? _adding;

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  /// Closes the sheet, then saves: the list behind it changes with the
  /// sheet on its way out.
  Future<void> _save(SharedItem item, ImportPlan plan) async {
    if (_adding != null) return;
    setState(() => _adding = plan);
    final importer = ref.read(drillImporterProvider);
    final onSaved = widget.onSaved;
    final onFailed = widget.onFailed;
    Navigator.of(context).pop();
    final ImportPlan saved;
    try {
      saved = await importer.save(item);
    } catch (e) {
      // The sheet is gone, so without a word the tap would look as if it
      // had done nothing.
      onFailed();
      if (e is Exception) return;
      rethrow;
    }
    if (saved.canAdd) onSaved(saved);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(drillInboxProvider, (previous, next) {
      if (previous == null || next == null || next == previous) return;
      _settling?.cancel();
      setState(() {
        _settling = Timer(_settleTime, () {
          if (mounted) setState(() => _settling = null);
        });
      });
    });
    final waiting = ref.watch(drillInboxProvider);
    // A code that comes in now is for the next sheet.
    if (_adding == null) _shown = waiting ?? _shown;
    final code = _shown;
    final sensitivity =
        ref.watch(settingsProvider.select((s) => s.sensitivityPercent));
    final result = code == null
        ? null
        : DrillCode.decode(code, sensitivityPercent: sensitivity);

    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) {
        // Shown is dealt with, whichever way the sheet went.
        if (didPop && code != null) {
          ref.read(drillInboxProvider.notifier).done(code);
        }
      },
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: switch (result) {
            // Opened with nothing waiting.
            null => const SizedBox.shrink(),
            DrillCodeValid(:final item) => _Preview(
                item: item,
                sensitivity: sensitivity,
                adding: _adding,
                onSave: _settling == null ? (plan) => _save(item, plan) : null,
              ),
            DrillCodeInvalid() => const _Notice(
                icon: Icons.link_off,
                titleKey: 'import.invalidTitle',
                bodyKey: 'import.invalidBody',
              ),
            DrillCodeNewer() => const _Notice(
                icon: Icons.system_update,
                titleKey: 'import.newerTitle',
                bodyKey: 'import.newerBody',
              ),
          },
        ),
      ),
    );
  }
}

/// A code that cannot be shown as a drill: what is wrong with it, and OK.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.titleKey,
    required this.bodyKey,
  });

  final IconData icon;
  final String titleKey;
  final String bodyKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            context.tr(titleKey),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(context.tr(bodyKey), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          _BigButton(
            label: context.tr('common.ok'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class _Preview extends ConsumerWidget {
  const _Preview({
    required this.item,
    required this.sensitivity,
    required this.adding,
    required this.onSave,
  });

  final SharedItem item;
  final int sensitivity;

  /// What the sheet is adding, once it closes for that.
  final ImportPlan? adding;

  /// Null while the button that adds is off.
  final ValueChanged<ImportPlan>? onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Against what is saved now, so the preview says "already saved" the
    // moment that is true. Not about what it is adding itself.
    final plan = adding ??
        ImportPlan.of(
          item,
          drills: ref.watch(customDrillsProvider),
          playlists: ref.watch(drillPlaylistsProvider),
        );
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final onSave = this.onSave;
    final shared = item;
    final isDrill = shared is SharedDrill;

    // What the user should know before adding, most pressing first.
    final String note;
    if (plan.alreadySaved) {
      note = context
          .tr(isDrill ? 'import.alreadyDrill' : 'import.alreadyPlaylist');
    } else if (plan.noRoom) {
      note = context.tr('import.noRoom');
    } else if (plan.renamed) {
      note = context.tr(
        isDrill ? 'import.renamedDrill' : 'import.renamedPlaylist',
        args: {'name': plan.sharedName, 'newName': plan.name},
      );
    } else {
      note = context.tr(
        isDrill ? 'import.sensitivityNote' : 'import.playlistNote',
        args: {'sensitivity': sensitivity},
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            context.tr(isDrill ? 'import.drillTitle' : 'import.playlistTitle'),
            style: theme.textTheme.titleLarge,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LabelledText(
            label: context.tr('import.nameLabel'),
            text: item.name,
            maxLines: 2,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
            detail: shared.summary(context),
          ),
        ),
        if (shared is SharedPlaylist)
          Flexible(
            child: SheetScroll(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 4),
                children: [
                  // In the part that scrolls, so the button that adds stays
                  // in view. Long ones open on a tap: the drills under
                  // them start where they can be seen.
                  if (shared.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: LabelledText(
                        label: context.tr('playlists.notes'),
                        text: shared.notes,
                        maxLines: 6,
                        opens: true,
                      ),
                    ),
                  for (final (i, drill) in shared.drills.indexed)
                    ListTile(
                      dense: true,
                      leading: SizedBox(
                        width: 24,
                        child: Text(
                          '${i + 1}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      title: Text(
                        drill.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(drill.timing(context)),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(note, style: muted),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: plan.canAdd
              ? _BigButton(
                  icon: isDrill
                      ? Icons.bookmark_add_outlined
                      : Icons.playlist_add,
                  label: context.tr(
                    isDrill ? 'import.addDrill' : 'import.addPlaylist',
                  ),
                  onPressed: onSave == null ? null : () => onSave(plan),
                )
              : _BigButton(
                  label: context.tr('common.ok'),
                  onPressed: () => Navigator.of(context).pop(),
                ),
        ),
        if (plan.canAdd)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.tr('common.cancel')),
            ),
          )
        else
          const SizedBox(height: 12),
      ],
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style =
        FilledButton.styleFrom(minimumSize: const Size.fromHeight(52));
    final icon = this.icon;
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: Text(label))
        : FilledButton.icon(
            style: style,
            icon: Icon(icon),
            label: Text(label),
            onPressed: onPressed,
          );
  }
}
