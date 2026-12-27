// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_playlist.dart';
import '../utils/insert_limit_formatter.dart';
import '../utils/own_page.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/fitted_title.dart';

/// The notes of a playlist, opened for writing (issue #108): one field
/// that fills the page, with a count of how much of it is used.
///
/// Save closes the page with the text as it is to be stored, which is
/// empty when the notes are to go. Closing it any other way stores
/// nothing, and asks first if something was changed.
class PlaylistNotesScreen extends StatefulWidget {
  const PlaylistNotesScreen({super.key, required this.initial});

  /// The notes as they are stored now.
  final String initial;

  @override
  State<PlaylistNotesScreen> createState() => _PlaylistNotesScreenState();
}

class _PlaylistNotesScreenState extends State<PlaylistNotesScreen> {
  late final TextEditingController _controller;

  /// Whether Save would store something else than what is stored.
  var _changed = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial)
      ..addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The text as Save stores it.
  String get _notes => DrillPlaylist.normalizeNotes(_controller.text);

  void _onChanged() {
    final changed = _notes != widget.initial;
    if (changed != _changed) setState(() => _changed = changed);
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
    return PopScope<String>(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askToDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: FittedTitle(context.tr('playlists.notes')),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(_notes),
                child: Text(context.tr('common.save')),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _controller,
              autofocus: true,
              // As tall as the page, the text starting at its top.
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              // The field's own limit counts as a reader does and shows
              // the count under it. Left alone it would make room for new
              // text by deleting the end of the notes, so the formatter
              // before it shortens the new text.
              maxLength: DrillPlaylist.maxNotesLength,
              inputFormatters: const [
                InsertLimitFormatter(DrillPlaylist.maxNotesLength),
              ],
              decoration: InputDecoration(
                hintText: context.tr('playlists.notesHint'),
                hintMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
