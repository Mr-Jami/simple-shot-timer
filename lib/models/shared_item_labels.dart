// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/widgets.dart';

import '../i18n/app_localizations.dart';
import '../utils/time_format.dart';
import 'drill_config.dart';
import 'shared_item.dart';

/// Localized descriptions of what is shared, in the style of
/// [DrillConfigLabels]. The sender's sheet and the receiver's preview show
/// the same lines.
extension SharedItemLabels on SharedItem {
  String summary(BuildContext context) => switch (this) {
        final SharedDrill drill => drill.timing(context),
        final SharedPlaylist playlist => playlist.overview(context),
      };
}

extension SharedDrillLabels on SharedDrill {
  /// What the drill runs, as the Drills tab lists it, without the
  /// sensitivity: that is not part of what is shared.
  String timing(BuildContext context) => config.chipLabels(context).join(' · ');
}

extension SharedPlaylistLabels on SharedPlaylist {
  /// How many drills, how it moves on and about how long it takes, e.g.
  /// "3 drills · Auto-play, 10s break · About 4:20 min".
  String overview(BuildContext context) {
    final time = formatMinutes(length.inMilliseconds);
    return [
      drills.length == 1
          ? context.tr('playlists.drillCountOne')
          : context.tr('playlists.drillCount', args: {'count': drills.length}),
      autoPlay
          ? context.tr('playlists.modeAuto', args: {'seconds': breakSeconds})
          : context.tr('playlists.modeManual'),
      context.tr('share.length', args: {'time': time}),
    ].join(' · ');
  }
}
