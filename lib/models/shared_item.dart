// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'custom_drill.dart';
import 'drill_config.dart';
import 'drill_playlist.dart';
import 'enums.dart';
import 'shared_name.dart';
import 'shared_notes.dart';

// What people pass on to each other (issue #92): a drill or a playlist with
// nothing in it that belongs to one phone. `DrillCode` writes these as text
// and reads them back.

/// What a drill code holds: one drill, or a playlist with its drills.
sealed class SharedItem {
  const SharedItem({required this.name});

  final String name;
}

/// A drill as it is shared: its name and what it runs.
final class SharedDrill extends SharedItem {
  const SharedDrill({required super.name, required this.config});

  /// [drill] as it leaves this phone, its name made fit to travel
  /// ([SharedName.clean]).
  SharedDrill.of(CustomDrill drill)
      : this(name: SharedName.clean(drill.name), config: drill.config);

  /// The sensitivity in it is this phone's own and never part of a code:
  /// it belongs to a gun, a place and a phone, not to a drill (issue #68).
  final DrillConfig config;
}

/// A playlist as it is shared. It carries its drills themselves: the ids a
/// stored playlist refers to mean nothing on another phone.
final class SharedPlaylist extends SharedItem {
  const SharedPlaylist({
    required super.name,
    required this.autoPlay,
    required this.breakSeconds,
    required this.drills,
    this.notes = '',
  });

  /// [playlist] as it leaves this phone: the drills it would run now, in
  /// order ([DrillPlaylist.playableFrom]), and its notes made fit to travel
  /// ([SharedNotes.clean]).
  SharedPlaylist.of(DrillPlaylist playlist, List<CustomDrill> saved)
      : this(
          name: SharedName.clean(playlist.name),
          notes: SharedNotes.clean(playlist.notes),
          autoPlay: playlist.autoPlay,
          breakSeconds: playlist.breakSeconds,
          drills: [
            for (final drill in playlist.playableFrom(saved))
              SharedDrill.of(drill),
          ],
        );

  final bool autoPlay;
  final int breakSeconds;
  final List<SharedDrill> drills;

  /// What its sender wrote about it (issue #108), or empty for nothing.
  /// To the phone that receives it these are a stranger's words, like the
  /// name.
  final String notes;

  /// About how long one play-through takes: every drill with its start
  /// delay (the middle of a random one) up to its last beep, and under
  /// auto-play the breaks between them.
  Duration get length {
    var ms = autoPlay && drills.length > 1
        ? (drills.length - 1) * breakSeconds * 1000
        : 0;
    for (final drill in drills) {
      final c = drill.config;
      ms += switch (c.delayMode) {
        DelayMode.instant => 0,
        DelayMode.fixed => c.fixedDelayMs,
        DelayMode.random => (c.randomDelayMinMs + c.randomDelayMaxMs) ~/ 2,
      };
      ms += c.lastBeepMs ?? 0;
    }
    return Duration(milliseconds: ms);
  }
}
