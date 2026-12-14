// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../i18n/app_localizations.dart';
import 'custom_drill.dart';
import 'drill_config.dart';

/// A named list of saved drills that run one after another (issue #89).
///
/// A playlist holds the ids of its drills, not copies: renaming or
/// overwriting a saved drill shows in every playlist it is part of. Names
/// follow the rules of drill names ([CustomDrill.normalizeName],
/// [CustomDrill.maxNameLength]).
class DrillPlaylist {
  const DrillPlaylist({
    required this.id,
    required this.name,
    this.drillIds = const [],
    this.autoPlay = true,
    this.breakSeconds = defaultBreakSeconds,
  });

  /// Throws [FormatException] on a missing id or blank name; [decodeList]
  /// turns that into "skip this entry". Everything else falls back: entries
  /// of the drill list that are not ids are dropped, and a break outside the
  /// range is pulled into it.
  factory DrillPlaylist.fromMap(Map<String, Object?> map) {
    final id = map['id'];
    if (id is! int) throw const FormatException('playlist without id');
    final rawName = map['name'];
    final name = CustomDrill.normalizeName(rawName is String ? rawName : '');
    if (name.isEmpty) throw const FormatException('playlist without name');
    final rawIds = map['drill_ids'];
    final autoPlay = map['auto_play'];
    final breakSeconds = map['break_seconds'];
    return DrillPlaylist(
      id: id,
      name: name,
      drillIds: [
        if (rawIds is List) ...rawIds.whereType<int>().take(maxDrills),
      ],
      autoPlay: autoPlay is bool ? autoPlay : true,
      breakSeconds: breakSeconds is num && breakSeconds.isFinite
          ? breakSeconds.toInt().clamp(0, maxBreakSeconds)
          : defaultBreakSeconds,
    );
  }

  /// Most drills one playlist holds. Keeps the progress marks on the Timer
  /// tab wide enough to read.
  static const int maxDrills = 20;

  static const int maxBreakSeconds = 120;
  static const int defaultBreakSeconds = 10;

  /// Stable identity, assigned by the notifier as max(existing ids) + 1 and
  /// never shown to the user.
  final int id;
  final String name;

  /// [CustomDrill.id]s in the order they run. The same drill may appear more
  /// than once, e.g. a warm-up at the start and at the end.
  final List<int> drillIds;

  /// On: a drill ends by itself after its last beep and the next one starts
  /// after [breakSeconds]. Off: the user ends each drill with STOP and
  /// starts the next one by hand.
  final bool autoPlay;

  /// The break before the next drill while [autoPlay] is on. The next
  /// drill's own start delay runs after it.
  final int breakSeconds;

  bool get isFull => drillIds.length >= maxDrills;

  DrillPlaylist copyWith({
    String? name,
    List<int>? drillIds,
    bool? autoPlay,
    int? breakSeconds,
  }) =>
      DrillPlaylist(
        id: id,
        name: name ?? this.name,
        drillIds: drillIds ?? this.drillIds,
        autoPlay: autoPlay ?? this.autoPlay,
        breakSeconds: breakSeconds ?? this.breakSeconds,
      );

  /// The drills a play-through runs, in order: the saved drill behind each
  /// entry, if it has a last beep to end on. A drill overwritten into a
  /// Standard drill stays in the list and is skipped, as is an entry whose
  /// drill is not in [drills].
  List<CustomDrill> playableFrom(List<CustomDrill> drills) {
    final byId = {for (final d in drills) d.id: d};
    return [
      for (final id in drillIds)
        if (byId[id] case final drill? when drill.config.hasLastBeep) drill,
    ];
  }

  /// Whether PLAY has anything to run.
  bool canPlay(List<CustomDrill> drills) => playableFrom(drills).isNotEmpty;

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'drill_ids': drillIds,
        'auto_play': autoPlay,
        'break_seconds': breakSeconds,
      };

  static String encodeList(List<DrillPlaylist> playlists) =>
      jsonEncode([for (final p in playlists) p.toMap()]);

  /// Never throws. A corrupt blob yields an empty list and a corrupt entry is
  /// skipped, so a bad prefs value can't take the app down at startup.
  static List<DrillPlaylist> decodeList(String? json) {
    if (json == null || json.isEmpty) return const [];
    final Object? raw;
    try {
      raw = jsonDecode(json);
    } on FormatException {
      return const [];
    }
    if (raw is! List) return const [];
    final playlists = <DrillPlaylist>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        playlists.add(DrillPlaylist.fromMap(Map<String, Object?>.from(entry)));
      } on FormatException {
        continue;
      }
    }
    return playlists;
  }
}

/// Localized descriptions of a [DrillPlaylist], in the style of
/// [DrillConfigLabels].
extension DrillPlaylistLabels on DrillPlaylist {
  /// How many drills it holds and how it moves on, e.g. "3 drills ·
  /// Auto-play, 10s break".
  String summary(BuildContext context) => [
        switch (drillIds.length) {
          0 => context.tr('playlists.noDrills'),
          1 => context.tr('playlists.drillCountOne'),
          final count =>
            context.tr('playlists.drillCount', args: {'count': count}),
        },
        autoPlay
            ? context.tr('playlists.modeAuto', args: {'seconds': breakSeconds})
            : context.tr('playlists.modeManual'),
      ].join(' · ');
}
