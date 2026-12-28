// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n/app_localizations.dart';
import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import '../utils/insert_limit_formatter.dart';
import '../utils/own_page.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/drill_controls.dart';
import '../widgets/fitted_title.dart';
import '../widgets/settings_widgets.dart';

/// What the drill editor hands back on Save: the name as it is to be
/// stored, and the drill.
typedef DrillDraft = ({String name, DrillConfig config});

/// A drill opened for writing (issue #107): its name, then the controls of
/// Timer setup over a drill of its own, then the sensitivity. A new
/// drill and a saved one are edited on the same page.
///
/// The page works on a draft and stores nothing. Save closes it with the
/// draft, for whoever opened it to store, unless [confirmSave] says no;
/// closing it any other way hands back nothing, and asks first if something
/// was changed. The settings are read by nobody here and written by nobody,
/// so the timer runs what it ran before.
class DrillEditorScreen extends StatefulWidget {
  const DrillEditorScreen({
    super.key,
    required this.title,
    this.initialName = '',
    required this.initialConfig,
    required this.nameTaken,
    this.confirmSave,
    this.currentSettings,
    this.standardAllowed = true,
  });

  /// "New drill" or "Edit drill".
  final String title;

  /// The drill's name as it is stored, or empty for a new drill.
  final String initialName;

  /// What the controls start from.
  final DrillConfig initialConfig;

  /// Whether another drill has the name, which arrives as it would be
  /// stored. Asked as the name is typed and once more at Save: a drill
  /// someone shared can be added while this page is open.
  final bool Function(String name) nameTaken;

  /// Asked at Save about the drill that is about to be handed back, while
  /// the page is still open: the place for a question to the user. False
  /// leaves the page open, with the draft as it is. Null for nothing to ask.
  final Future<bool> Function(BuildContext context, DrillConfig config)?
      confirmSave;

  /// The drill the settings hold, for a saved drill that is being edited:
  /// the page then offers to take its values over. Null for a new drill,
  /// which starts from them anyway.
  final DrillConfig? currentSettings;

  /// See [DrillControls.standardAllowed].
  final bool standardAllowed;

  @override
  State<DrillEditorScreen> createState() => _DrillEditorScreenState();
}

class _DrillEditorScreenState extends State<DrillEditorScreen> {
  late final TextEditingController _name;
  late DrillConfig _config;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName)
      // The name decides whether Save is there and what closing asks.
      ..addListener(() => setState(() {}));
    _config = widget.initialConfig;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The name as Save stores it.
  String get _normalized => CustomDrill.normalizeName(_name.text);

  bool get _taken => _normalized.isNotEmpty && widget.nameTaken(_normalized);

  /// Whether Save has a drill to hand back: one with a name, which no other
  /// drill has.
  bool get _canSave => _normalized.isNotEmpty && !_taken;

  /// Whether Save would store something else than what is stored.
  bool get _changed =>
      _normalized != widget.initialName || _config != widget.initialConfig;

  void _change(DrillConfigChange change) =>
      setState(() => _config = change(_config));

  Future<void> _save() async {
    final confirmSave = widget.confirmSave;
    if (_canSave && confirmSave != null) {
      if (!await confirmSave(context, _config) || !mounted) return;
    }
    // Asked again: the name can have been taken since the last key. If it
    // was, the page is built once more, so that it says so under the name.
    if (!_canSave) {
      setState(() {});
      return;
    }
    Navigator.of(context).pop<DrillDraft>((name: _normalized, config: _config));
  }

  /// The close button, Back or the back gesture, with changes that Save
  /// has not stored.
  Future<void> _askToDiscard() async {
    final discard = await confirmDialog(
      context,
      title: context.tr('common.discardChanges'),
      confirmLabel: context.tr('common.discard'),
      cancelLabel: context.tr('common.keepEditing'),
    );
    if (discard && mounted) closeOwnPage(context);
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.currentSettings;
    return PopScope<DrillDraft>(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askToDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: FittedTitle(widget.title),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TextButton(
                onPressed: _canSave ? _save : null,
                child: Text(context.tr('common.save')),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                // Not focused when the page opens: the keyboard would cover
                // the controls the page is there for.
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  // The first shortens what is put in past the limit, the
                  // second is Flutter's own limit behind it; see
                  // [InsertLimitFormatter].
                  inputFormatters: [
                    const InsertLimitFormatter(CustomDrill.maxNameLength),
                    LengthLimitingTextInputFormatter(CustomDrill.maxNameLength),
                  ],
                  decoration: InputDecoration(
                    labelText: context.tr('drills.nameLabel'),
                    errorText: _taken ? context.tr('drills.nameExists') : null,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              if (current != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4, top: 8),
                    child: TextButton.icon(
                      icon: const Icon(Icons.settings_outlined),
                      label: Text(context.tr('drills.useCurrentSettings')),
                      // Nothing to take over once the draft is what the
                      // settings hold.
                      onPressed: _config == current
                          ? null
                          : () => setState(() => _config = current),
                    ),
                  ),
                ),
              DrillControls(
                config: _config,
                onChange: _change,
                standardAllowed: widget.standardAllowed,
              ),
              SettingsSection(context.tr('settings.section.shotDetection')),
              SensitivitySlider(
                value: _config.sensitivityPercent,
                onChanged: (v) =>
                    _change((c) => c.copyWith(sensitivityPercent: v)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
