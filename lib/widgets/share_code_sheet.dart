// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n/app_localizations.dart';
import 'labelled_text.dart';
import 'qr_code_view.dart';
import 'sheet_scroll.dart';

/// Shows a drill or a playlist ready to hand on (issue #92): its link as a
/// QR code for the phone next to this one, a button that opens the system's
/// share sheet with the link, and one that copies it.
///
/// [notes] are the notes that go out with a playlist (issue #108), as the
/// receiver gets them. The sheet shows their first lines, so that nobody
/// sends words they meant to keep, and says that the link holds them.
///
/// [onShare] gets the place of the button it was tapped on, which a tablet
/// needs to hang its share sheet on.
Future<void> showShareCodeSheet(
  BuildContext context, {
  required String title,
  required String name,
  required String summary,
  required String link,
  required Future<void> Function(Rect origin) onShare,
  String notes = '',
}) =>
    showModalBottomSheet<void>(
      context: context,
      // As tall as the code and the buttons need.
      isScrollControlled: true,
      builder: (_) => _ShareCodeSheet(
        title: title,
        name: name,
        summary: summary,
        notes: notes,
        link: link,
        onShare: onShare,
      ),
    );

class _ShareCodeSheet extends StatefulWidget {
  const _ShareCodeSheet({
    required this.title,
    required this.name,
    required this.summary,
    required this.notes,
    required this.link,
    required this.onShare,
  });

  final String title;
  final String name;
  final String summary;
  final String notes;
  final String link;
  final Future<void> Function(Rect origin) onShare;

  @override
  State<_ShareCodeSheet> createState() => _ShareCodeSheetState();
}

class _ShareCodeSheetState extends State<_ShareCodeSheet> {
  /// The link is on the clipboard: Copy shows a check mark.
  var _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.link));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final big = FilledButton.styleFrom(minimumSize: const Size.fromHeight(52));
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: SheetScroll(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 16),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: QrCodeView(
                      data: widget.link,
                      semanticLabel: context.tr('share.qrLabel'),
                      tooLong: Text(
                        context.tr('share.qrTooLong'),
                        textAlign: TextAlign.center,
                        style: muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(widget.summary, textAlign: TextAlign.center, style: muted),
                if (widget.notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  LabelledText(
                    label: context.tr('playlists.notes'),
                    text: widget.notes,
                    maxLines: 3,
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  context.tr(
                    widget.notes.isEmpty ? 'share.note' : 'share.noteWithNotes',
                  ),
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (button) => FilledButton.icon(
                    style: big,
                    icon: Icon(Icons.adaptive.share_outlined),
                    label: Text(context.tr('share.sendLink')),
                    onPressed: () {
                      final box = button.findRenderObject()! as RenderBox;
                      widget.onShare(box.localToGlobal(Offset.zero) & box.size);
                    },
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: Icon(_copied ? Icons.check : Icons.copy),
                  label: Text(
                    context.tr(_copied ? 'share.copied' : 'share.copyLink'),
                  ),
                  onPressed: _copy,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
