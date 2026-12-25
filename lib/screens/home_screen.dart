// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../i18n/app_localizations.dart';
import '../models/app_settings.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';
import '../models/playlist_session.dart';
import '../models/timer_state.dart';
import '../models/timer_string.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/history_provider.dart';
import '../providers/playlist_player_provider.dart';
import '../providers/providers.dart';
import '../providers/settings_provider.dart';
import '../providers/string_provider.dart';
import '../providers/timer_provider.dart';
import '../utils/motion.dart';
import '../utils/time_format.dart';
import '../widgets/big_time_display.dart';
import '../widgets/mic_level_meter.dart';
import '../widgets/mic_refused_panel.dart';
import '../widgets/notice_panel.dart';
import '../widgets/pill_button.dart';
import '../widgets/playlist_bar.dart';
import '../widgets/round_action_button.dart';
import '../widgets/shot_time_dialog.dart';
import 'mic_flows.dart';
import 'review_screen.dart';

/// Pushes [screen] from the timer and, on return, lets a finished result
/// collapse back to idle. Leaving the timer is the natural end of a result;
/// coming back to a stale "TOTAL" would read as current.
typedef OpenScreen = Future<void> Function(Widget screen);

/// The Timer tab: no header, the whole height for the string and the one
/// button. Hosted by `MainShell`, which owns the bottom bar and the flash.
///
/// While a playlist plays (issue #89) a bar on top says which one and where
/// the user is in it, and the button is joined by a second one once there
/// is a choice: on to the next drill, or the same one again.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timerProvider);
    final playlist = ref.watch(playlistPlayerProvider);

    final error = state.error;

    // A shot added to a saved string is not saved yet, and Review can still
    // change the string: the result has to follow.
    final unsavedIn = state.saveFailure == null ? null : state.savedStringId;
    if (unsavedIn != null) {
      ref.listen(stringByIdProvider(unsavedIn), (_, read) {
        final string = read.isLoading ? null : read.valueOrNull;
        if (string == null) return;
        ref.read(timerProvider.notifier).showHeld(unsavedIn, string.shots);
      });
    }

    Future<void> open(Widget screen) async {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => screen),
      );
      ref.read(timerProvider.notifier).resetIfFinished();
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            AnimatedSize(
              duration: motion(context, kMotionMedium),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: playlist == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: PlaylistBar(
                        session: playlist,
                        // Not during a string, and not while one is on its
                        // way to the timer.
                        onEnd: state.inProgress || playlist.launching
                            ? null
                            : ref.read(playlistPlayerProvider.notifier).end,
                      ),
                    ),
            ),
            Expanded(
              child: _TimerArea(state: state, playlist: playlist, onOpen: open),
            ),
            const SizedBox(height: 16),
            NoticePanel(
              icon: Icons.error_outline,
              text: switch (state.saveFailure) {
                null => null,
                SaveFailure.other => context.tr('errors.saveFailed'),
                SaveFailure.storageFull => '${context.tr('errors.saveFailed')} '
                    '${context.tr('errors.storageFull')}',
              },
              actionLabel: context.tr('common.tryAgain'),
              onAction: ref.read(timerProvider.notifier).saveAgain,
            ),
            // A start that failed. START, right below, is what tries again.
            NoticePanel(
              icon: Icons.error_outline,
              text: error == null ? null : context.tr(error),
            ),
            const MicRefusedPanel(),
            _Controls(state: state, playlist: playlist),
          ],
        ),
      ),
    );
  }
}

/// The big button, START or STOP, and next to it the quieter second choice
/// a playlist adds.
///
/// A playlist changes what the big button starts, never where it is: after
/// a drill it says NEXT, after the last one START OVER, and during a break
/// NEXT skips the rest of it. The round button beside it runs the drill
/// again, shown by its icon alone, or during a break STOPs the next one
/// from starting by itself.
class _Controls extends ConsumerWidget {
  const _Controls({required this.state, required this.playlist});
  final TimerState state;
  final PlaylistSession? playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.read(timerProvider.notifier);
    final player = ref.read(playlistPlayerProvider.notifier);
    final p = playlist;

    // Only START can be the first tap that needs the microphone. The other
    // buttons follow a run.
    VoidCallback first(Future<void> Function() start) =>
        () => startWithMicReason(context, ref, start);

    (IconData, String, VoidCallback) big() {
      if (state.inProgress) return (Icons.stop, 'home.stop', timer.stop);
      if (p == null) {
        return (Icons.play_arrow, 'home.start', first(timer.start));
      }
      if (p.complete) {
        return (Icons.skip_previous, 'playlists.startOver', player.startOver);
      }
      if (p.stepDone) {
        return (Icons.skip_next, 'playlists.startNext', player.startNext);
      }
      return (Icons.play_arrow, 'home.start', first(player.start));
    }

    Widget? round() {
      if (state.inProgress || p == null) return null;
      if (p.onBreak) {
        return RoundActionButton(
          key: const ValueKey('stopBreak'),
          icon: Icons.stop,
          label: context.tr('home.stop'),
          onPressed: player.stopBreak,
        );
      }
      if (p.stepDone) {
        return RoundActionButton(
          key: const ValueKey('again'),
          icon: Icons.replay,
          label: context.tr('playlists.again'),
          showLabel: false,
          onPressed: player.start,
        );
      }
      return null;
    }

    final (icon, label, action) = big();
    final second = round();
    return Row(
      children: [
        AnimatedSize(
          duration: motion(context, kMotionMedium),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          child: second == null
              ? const SizedBox(height: PillButton.height)
              : Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: second,
                ),
        ),
        Expanded(
          child: PillButton(
            icon: icon,
            label: context.tr(label),
            onPressed: action,
            background: state.inProgress ? Colors.red : null,
            foreground: state.inProgress ? Colors.white : null,
            contentKey: ValueKey(label),
          ),
        ),
      ],
    );
  }
}

class _TimerArea extends ConsumerWidget {
  const _TimerArea({
    required this.state,
    required this.playlist,
    required this.onOpen,
  });
  final TimerState state;
  final PlaylistSession? playlist;
  final OpenScreen onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final p = playlist;
    // A playlist names its drill itself. The saved drill the settings match
    // could be another one with the same values.
    final activeDrillName = p?.current.name ??
        ref.watch(activeDrillProvider.select((d) => d?.name));
    final onBreak = p != null && p.onBreak;
    return LayoutBuilder(builder: (context, box) {
      // A short screen with a playlist's bar on top: the views give up the
      // room they reserve above the centrepiece.
      final compact = box.maxHeight < _compactBelow;
      final Widget view = onBreak
          ? _BreakView(state: state, playlist: p, compact: compact)
          : switch (state.phase) {
              TimerPhase.idle => _IdleView(
                  settings: settings,
                  activeDrillName: activeDrillName,
                  playlist: p,
                  onOpen: onOpen,
                ),
              TimerPhase.countdown => _CountdownView(
                  state: state,
                  settings: settings,
                  activeDrillName: activeDrillName,
                  compact: compact,
                ),
              TimerPhase.running => _RunningView(
                  state: state,
                  settings: settings,
                  compact: compact,
                ),
              TimerPhase.finished => _FinishedView(
                  state: state,
                  compact: compact,
                  showButtons: box.maxHeight >= _buttonsFrom,
                  onOpen: onOpen,
                ),
            };
      return _switcher(context, onBreak ? 'break' : state.phase, view);
    });
  }

  /// Below this height the running view no longer has room for its top
  /// slot, the number and the stats.
  static const double _compactBelow = 320;

  /// Below this height a result goes without its two buttons, so that the
  /// time can still be read. It only gets there on a short screen with the
  /// panel of a failed save, and saving the string comes first then.
  static const double _buttonsFrom = 220;

  /// Fades from one view to the next. A new [key] counts as a new view.
  Widget _switcher(BuildContext context, Object key, Widget view) {
    return AnimatedSwitcher(
      duration: motion(context, kMotionMedium),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(key: ValueKey(key), child: view),
    );
  }
}

/// Reserves the same height above the centrepiece in the countdown and
/// running views, so STAND BY and the big number sit on one anchor. On a
/// [compact] screen it is only as tall as what it holds.
class _TopSlot extends StatelessWidget {
  const _TopSlot({required this.child, this.compact = false});
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 0 : 104),
        child: Align(alignment: Alignment.topCenter, child: child),
      );
}

/// Shrinks [child] to the room there is, at its full width, instead of
/// letting it spill over its neighbours. Only a short screen ever makes it
/// shrink anything.
class _Fit extends StatelessWidget {
  const _Fit({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth),
            child: child,
          ),
        ),
      );
}

/// The block under the centrepiece: optional notice, stat row, and the mic
/// line. The countdown renders it invisible so the layout does not move
/// when the string starts.
class _RunFooter extends StatelessWidget {
  const _RunFooter({
    required this.stats,
    required this.line,
    this.notice,
    this.visible = true,
  });

  final Widget stats;
  final Widget line;
  final Widget? notice;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        stats,
        const SizedBox(height: 12),
        line,
      ],
    );
    return Column(
      children: [
        if (notice != null) ...[notice!, const SizedBox(height: 8)],
        Visibility(
          visible: visible,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: body,
        ),
      ],
    );
  }
}

class _IdleView extends ConsumerWidget {
  const _IdleView({
    required this.settings,
    required this.activeDrillName,
    required this.playlist,
    required this.onOpen,
  });
  final AppSettings settings;
  final String? activeDrillName;
  final PlaylistSession? playlist;
  final OpenScreen onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Null too when the history could not be read: `value` would throw.
    final history = ref.watch(historyProvider).valueOrNull;
    final last = history == null || history.isEmpty ? null : history.first;
    // Back on the tab after a drill of a playlist: the big button starts
    // the next drill, so that is the one to describe.
    final p = playlist;
    final next = p?.upNext;
    return Center(
      child: _Fit(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined,
                size: 96, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr('home.ready'),
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              p != null && p.complete
                  ? context.tr('playlists.finished')
                  : next != null
                      ? context.tr('playlists.next', args: {'name': next.name})
                      : context.tr('home.pressStartToBegin'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            _SettingsSummary(
              config: next?.config ?? DrillConfig.fromSettings(settings),
              activeDrillName: next == null ? activeDrillName : null,
            ),
            if (last != null) ...[
              const SizedBox(height: 16),
              _LastStringLine(
                string: last,
                onTap: () => onOpen(ReviewScreen(stringId: last.id!)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A string's result on one line: "Last 4.31s · 6 shots".
String _lastResult(BuildContext context, int timeMs, int shots) => shots == 1
    ? context.tr('home.lastStringOne', args: {
        'seconds': formatSeconds(timeMs),
      })
    : context.tr('home.lastString', args: {
        'seconds': formatSeconds(timeMs),
        'count': shots,
      });

/// One line on the idle screen keeping the newest result within reach.
class _LastStringLine extends StatelessWidget {
  const _LastStringLine({required this.string, required this.onTap});
  final TimerString string;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _lastResult(context, string.totalTimeMs, string.shotCount),
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}

class _CountdownView extends StatelessWidget {
  const _CountdownView({
    required this.state,
    required this.settings,
    required this.activeDrillName,
    required this.compact,
  });
  final TimerState state;
  final AppSettings settings;
  final String? activeDrillName;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _TopSlot(
          compact: compact,
          // No room for the chips on a compact screen.
          child: compact
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _SettingsSummary(
                    config: DrillConfig.fromSettings(settings),
                    activeDrillName: activeDrillName,
                  ),
                ),
        ),
        Expanded(
          child: Center(
            child: _Fit(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.hourglass_top,
                    size: 96,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.tr('home.standBy'),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      letterSpacing: 4,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _RunFooter(
          visible: false,
          notice: state.beepInaudible ? const _InaudibleNotice() : null,
          stats: const _StatsRow(shotCount: 0, firstShotMs: null, splitMs: null),
          line: const SizedBox(height: 3),
        ),
      ],
    );
  }
}

/// The break before the next drill of a playlist with auto-play: the time
/// left, and what comes next. The result the last drill left behind stays
/// in view on top.
class _BreakView extends StatelessWidget {
  const _BreakView({
    required this.state,
    required this.playlist,
    required this.compact,
  });
  final TimerState state;
  final PlaylistSession playlist;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = state.lastShot;
    final next = playlist.upNext;
    return Column(
      children: [
        _TopSlot(
          compact: compact,
          child: Padding(
            padding: EdgeInsets.only(top: compact ? 0 : 16),
            child: Text(
              last == null
                  ? context.tr('home.noShotsDetected')
                  : _lastResult(context, last.timeMs, state.shotCount),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: _Fit(
              child: BigTimeDisplay(
                timeMs: (playlist.breakRemaining ?? 0) * 1000,
                label: context.tr('playlists.breakLabel'),
                format: formatMinutes,
              ),
            ),
          ),
        ),
        if (next != null) ...[
          Text(
            context.tr('playlists.next', args: {'name': next.name}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _SettingsSummary(config: next.config),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// A drill's configuration as read-only chips, led by the name of the
/// drill when there is one to show: the saved custom drill the current
/// settings match, or the playlist's own.
class _SettingsSummary extends StatelessWidget {
  const _SettingsSummary({required this.config, this.activeDrillName});
  final DrillConfig config;
  final String? activeDrillName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chips = config.chipLabels(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (activeDrillName != null) _ActiveDrillChip(name: activeDrillName!),
        for (final c in chips)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              c,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Emphasised pill naming the loaded custom drill (issue #24), so the user
/// sees at a glance which saved drill the chips next to it describe.
class _ActiveDrillChip extends StatelessWidget {
  const _ActiveDrillChip({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bookmark, size: 14, color: color),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RunningView extends StatelessWidget {
  const _RunningView({
    required this.state,
    required this.settings,
    required this.compact,
  });
  final TimerState state;
  final AppSettings settings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Show per-cycle data so the time + stats restart from zero at each par
    // beep — the user wants to see "this cycle's results", not a running
    // tally across cycles.
    final last = state.currentCycleLastShot;
    final displayMs = last?.timeMs ?? state.elapsedMs;
    final showCycleBanner = settings.drillMode == DrillMode.par &&
        settings.parRepeatCount > 1;
    return Column(
      children: [
        _TopSlot(
          compact: compact,
          child: showCycleBanner
              ? Text(
                  context.tr('home.cycleOf', args: {
                    'current': state.currentParIndex,
                    'total': settings.parRepeatCount,
                  }),
                  style: theme.textTheme.titleMedium?.copyWith(
                    letterSpacing: 2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: Center(
            child: _Fit(
              child: BigTimeDisplay(
                timeMs: displayMs,
                label: last == null
                    ? context.tr('home.time')
                    : context.tr('home.last'),
                pulseKey: state.shotCount,
              ),
            ),
          ),
        ),
        _RunFooter(
          notice: state.beepInaudible ? const _InaudibleNotice() : null,
          stats: _StatsRow(
            shotCount: state.currentCycleShotCount,
            firstShotMs: state.currentCycleFirstShotMs,
            splitMs: state.currentCycleLastSplitMs,
          ),
          line: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: MicLevelMeter(
              level: state.micLevel,
              threshold: settings.detectionThreshold,
              compact: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// One line, only while it is true: the beep cannot be heard. Tapping opens
/// the system volume control where the platform has one.
class _InaudibleNotice extends ConsumerWidget {
  const _InaudibleNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => ref.read(volumeServiceProvider).showVolumePanel(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.volume_off, size: 18, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.tr('home.beepInaudible'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishedView extends ConsumerWidget {
  const _FinishedView({
    required this.state,
    required this.compact,
    required this.showButtons,
    required this.onOpen,
  });
  final TimerState state;
  final bool compact;
  final bool showButtons;
  final OpenScreen onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notifier = ref.read(timerProvider.notifier);
    final addShot = OutlinedButton.icon(
      icon: const Icon(Icons.add),
      label: Text(context.tr('home.addShot')),
      // The run is over, so the time comes from the shooter (issue #118):
      // the field starts at the time of STOP. Cancel adds nothing, and a
      // run that detected nothing stays unsaved.
      onPressed: () async {
        final timeMs = await showShotTimeDialog(
          context,
          title: context.tr('home.addShot'),
          confirmLabel: context.tr('common.add'),
          initialMs: notifier.stopTimeMs,
        );
        if (timeMs != null) await notifier.addShotAfterRun(timeMs);
      },
    );

    if (state.nothingRecorded) {
      return Column(
        children: [
          Expanded(
            child: Center(
              child: _Fit(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.tr('home.noShotsDetected'),
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr('home.noShotsHint'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          addShot,
          const SizedBox(height: 8),
        ],
      );
    }

    final last = state.lastShot;
    final savedAt = state.savedAt;
    final time = BigTimeDisplay(
      timeMs: last?.timeMs ?? 0,
      label: context.tr('home.total'),
    );
    final stats = _StatsRow(
      shotCount: state.shotCount,
      firstShotMs: state.firstShotMs,
      splitMs: state.lastSplitMs,
    );
    return Column(
      children: [
        Expanded(
          child: Center(
            child: _Fit(
              // Little room, with a panel below: the stats shrink along.
              child: compact
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [time, stats],
                    )
                  : time,
            ),
          ),
        ),
        if (!compact) stats,
        if (showButtons) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.list_alt),
                label: Text(context.tr('home.review')),
                onPressed: state.savedStringId == null
                    ? null
                    : () =>
                        onOpen(ReviewScreen(stringId: state.savedStringId!)),
              ),
              addShot,
            ],
          ),
        ],
        // Not with the panel that says the save has failed. A shot added to
        // a saved string may be what is missing.
        if (state.saveFailure == null) ...[
          const SizedBox(height: 8),
          Text(
            savedAt == null
                ? ''
                : context.tr('home.savedAt', args: {
                    'time': DateFormat.jm(context.dateLocale)
                        .format(savedAt.toLocal()),
                  }),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.shotCount,
    required this.firstShotMs,
    required this.splitMs,
  });

  final int shotCount;
  final int? firstShotMs;
  final int? splitMs;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      // Flexible caps each stat at a third of the row so long translations
      // shrink (see _Stat) instead of overflowing it.
      children: [
        Flexible(
          child: _Stat(
            label: context.tr('home.stat.shots'),
            value: '$shotCount',
          ),
        ),
        Flexible(
          child: _Stat(
            label: context.tr('home.stat.first'),
            value: firstShotMs == null ? '--' : formatSeconds(firstShotMs!),
          ),
        ),
        Flexible(
          child: _Stat(
            label: context.tr('home.stat.split'),
            value: formatSplit(splitMs),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
