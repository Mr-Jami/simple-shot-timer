// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/enums.dart';
import '../providers/settings_provider.dart';
import '../providers/video_export_provider.dart';
import '../utils/time_format.dart';

/// Whether text is so large that things no longer fit side by side: a name
/// and its selector, Save and Share.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.15;

/// The export options, under the editor's video, where the export plays as
/// chosen: the string ([stringMs] long with the seconds around it) or the
/// whole video ([wholeMs]), the overlay's style and corner and the end card.
/// For a [tallFrame] (9:16 and the like) also whether the overlay keeps clear
/// of the buttons Reels, Shorts and TikTok draw over one. The choices are
/// kept.
///
/// As low as it can be, as the video gets the rest of the page: the names
/// stand beside the selectors, and above them only with large text.
class ExportOptions extends ConsumerWidget {
  const ExportOptions({
    super.key,
    required this.stringMs,
    required this.wholeMs,
    required this.tallFrame,
  });

  final int stringMs;
  final int wholeMs;
  final bool tallFrame;

  static const _corners = {
    HudCorner.topLeft: Icons.north_west,
    HudCorner.topRight: Icons.north_east,
    HudCorner.bottomLeft: Icons.south_west,
    HudCorner.bottomRight: Icons.south_east,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nameStyle = Theme.of(context).textTheme.titleSmall;
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;

    // Smaller rather than cut off where a segment is too narrow for it.
    Widget fitted(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

    // A screen reader says the name with the selector, also where the page
    // doesn't show it.
    Widget selector<T>(
      String key, {
      required List<ButtonSegment<T>> segments,
      required T selected,
      required ValueChanged<T> onChanged,
    }) =>
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: context.tr(key),
          child: SegmentedButton<T>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8)),
            segments: segments,
            selected: {selected},
            onSelectionChanged: (s) => onChanged(s.single),
          ),
        );

    final length = selector(
      'export.length',
      segments: [
        for (final (whole, key, ms) in [
          (false, 'export.length.string', stringMs),
          (true, 'export.length.whole', wholeMs),
        ])
          ButtonSegment(
            value: whole,
            label: fitted('${context.tr(key)} · ${formatMinutes(ms)}'),
          ),
      ],
      selected: settings.exportWholeVideo,
      onChanged: (v) => update((a) => a.copyWith(exportWholeVideo: v)),
    );
    final named = [
      (
        'export.style',
        selector(
          'export.style',
          segments: [
            for (final s in HudStyle.values)
              ButtonSegment(
                value: s,
                label: fitted(context.tr('export.style.${s.name}')),
              ),
          ],
          selected: settings.hudStyle,
          onChanged: (v) => update((a) => a.copyWith(hudStyle: v)),
        ),
      ),
      (
        'export.corner',
        selector(
          'export.corner',
          segments: [
            for (final MapEntry(key: corner, value: icon) in _corners.entries)
              ButtonSegment(
                value: corner,
                icon: Icon(icon),
                tooltip: context.tr('export.corner.${corner.name}'),
              ),
          ],
          selected: settings.hudCorner,
          onChanged: (v) => update((a) => a.copyWith(hudCorner: v)),
        ),
      ),
    ];

    Widget name(String key) =>
        ExcludeSemantics(child: Text(context.tr(key), style: nameStyle));

    Widget choice(String key, bool value, ValueChanged<bool> onChanged) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          title: Text(context.tr(key), style: nameStyle),
          value: value,
          onChanged: onChanged,
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          length,
          if (_largeText(context))
            for (final (key, choices) in named) ...[
              const SizedBox(height: 8),
              name(key),
              choices,
            ]
          else
            // Two columns of rows equally high, so both selectors start
            // right of the longer name.
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (key, _) in named)
                      SizedBox(
                        height: _row,
                        child: Center(widthFactor: 1, child: name(key)),
                      ),
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (_, choices) in named)
                        SizedBox(height: _row, child: choices),
                    ],
                  ),
                ),
              ],
            ),
          choice('export.endCard', settings.hudEndCard,
              (v) => update((a) => a.copyWith(hudEndCard: v))),
          if (tallFrame)
            choice('export.clearOfButtons', settings.hudClearOfButtons,
                (v) => update((a) => a.copyWith(hudClearOfButtons: v))),
        ],
      ),
    );
  }

  /// A selector (40) with room to tap above and below.
  static const double _row = 48;
}

/// Save to Photos and Share, for the export as the options have it. [onExport]
/// also gets where the tapped button is, for the share sheet to point at.
class ExportButtons extends StatefulWidget {
  const ExportButtons({super.key, required this.onExport});

  final void Function(ExportTarget target, Rect button) onExport;

  @override
  State<ExportButtons> createState() => _ExportButtonsState();
}

class _ExportButtonsState extends State<ExportButtons> {
  /// Save comes up where Export video was. While this runs, a tap is the
  /// second one of a double tap there and must not start the export.
  final _comingUp = Timer(kDoubleTapTimeout, () {});

  @override
  void dispose() {
    _comingUp.cancel();
    super.dispose();
  }

  void _tap(BuildContext button, ExportTarget target) {
    if (_comingUp.isActive) return;
    final box = button.findRenderObject()! as RenderBox;
    widget.onExport(target, box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 52);
    // Narrow, so that Save stays on one line in most languages.
    const padding = EdgeInsets.symmetric(horizontal: 12);
    Text label(String key) =>
        Text(context.tr(key), textAlign: TextAlign.center);
    final save = Builder(
      builder: (button) => FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: size, padding: padding),
        icon: const Icon(Icons.download_outlined),
        label: label('export.save'),
        onPressed: () => _tap(button, ExportTarget.photos),
      ),
    );
    final share = Builder(
      builder: (button) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: size, padding: padding),
        icon: const Icon(Icons.share_outlined),
        label: label('export.share'),
        onPressed: () => _tap(button, ExportTarget.share),
      ),
    );
    if (_largeText(context)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [save, const SizedBox(height: 8), share],
      );
    }
    return Row(
      children: [Expanded(child: save), const SizedBox(width: 8), share],
    );
  }
}
