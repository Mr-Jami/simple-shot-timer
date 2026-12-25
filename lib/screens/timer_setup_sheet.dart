// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_config.dart';
import '../providers/app_busy_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/drill_controls.dart';

/// Opens Timer setup over the Timer tab (issue #115): the controls for what
/// the next START runs.
///
/// Does nothing during a run. The chips that lead here are no buttons then,
/// but Ready still takes a tap while it fades out after START. What is not
/// checked here is a playlist, which decides the setup itself: whoever
/// offers the way here takes it back while one is playing.
void openTimerSetup(BuildContext context, WidgetRef ref) {
  if (ref.read(runInProgressProvider)) return;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _TimerSetupSheet(),
  );
}

/// [DrillControls] over the settings. A change is stored at once, so there
/// is nothing to save or to discard: Done, a swipe, a tap outside and Back
/// all only close the sheet.
class _TimerSetupSheet extends ConsumerWidget {
  const _TimerSetupSheet();

  /// How much of the screen the sheet takes, whatever it shows: another mode
  /// must not move the choices away from under the finger. The top of the
  /// Timer tab stays in view, where a result has its chips.
  static const double _heightShare = 0.75;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // START tapped just before a chip: the run comes up a moment later, and
    // nothing may cover its STOP.
    ref.listen(runInProgressProvider, (_, running) {
      if (running) Navigator.of(context).popUntil((route) => route.isFirst);
    });
    final config = ref.watch(settingsProvider.select(DrillConfig.fromSettings));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * _heightShare,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('setup.title'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.tr('common.done')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  DrillControls(
                    config: config,
                    onChange: ref.read(settingsProvider.notifier).updateDrill,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
