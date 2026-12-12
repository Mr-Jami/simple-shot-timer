// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../models/drill_import.dart';
import '../models/enums.dart';
import '../providers/app_busy_provider.dart';
import '../providers/mic_access_provider.dart';
import '../providers/playlist_player_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/timer_provider.dart';
import '../services/video/clip_audio_source.dart';
import '../services/watch_link.dart';
import '../utils/motion.dart';
import '../widgets/adaptive/app_navigation_bar.dart';
import '../widgets/flash_overlay.dart';
import 'custom_drill_flows.dart';
import 'custom_drills_screen.dart';
import 'drill_import_host.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'timer_setup_sheet.dart';
import 'video_screen.dart';

/// Five-tab shell: Timer, Drills, Video, History, Settings. Video shows
/// only where clips can be read (Android, until the iOS decoder exists).
///
/// The bar is inert while a string is in progress (greyed, not hidden) so a
/// stray tap near STOP does nothing and nothing on screen moves. The break
/// between two drills of a playlist counts as in progress: the next string
/// is about to start by itself. So does the moment between the tap on START
/// and the run on screen: leaving the tab then would leave STOP behind on
/// it, with the bar locked (issue #160).
///
/// A finished result stays on the Timer tab while another tab or a page is
/// open, until the next START (issue #160). The beep flash covers the whole
/// shell, bar included.
///
/// A drill or playlist shared with the user (issue #92) is shown from here,
/// over whichever tab or page is open; see [DrillImportHost].
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  /// The Drills tab's place in the bar, on every platform.
  static const int _drillsTab = 1;

  int _index = 0;
  WatchLink? _watch;

  @override
  void initState() {
    super.initState();
    if (WatchLink.isSupported) {
      _watch = WatchLink(
        read: () {
          final state = ref.read(timerProvider);
          if (ref.read(micRefusedProvider)) {
            return state.copyWith(error: 'mic.refused');
          }
          if (state.error == null && state.saveFailure != null) {
            return state.copyWith(error: 'errors.saveFailed');
          }
          return state;
        },
        runKeepAwake: () =>
            ref.read(timerProvider).inProgress ||
            ref.read(settingsProvider).keepScreenAwake,
        start: () => ref.read(timerProvider.notifier).start(
            allowed: () async =>
                await _watch!.ready() &&
                mounted &&
                ref.read(playlistPlayerProvider) == null),
        stop: () => ref.read(timerProvider.notifier).stop(),
        // A playlist owns its own start/next/break sequence on the phone.
        canStart: () =>
            ref.read(playlistPlayerProvider) == null &&
            ref.read(timerProvider.notifier).canStart,
        screenReady: () =>
            mounted &&
            _index == 0 &&
            (ModalRoute.of(context)?.isCurrent ?? false),
      );
      // listenManual is owned by this ConsumerState and closed on unmount.
      ref.listenManual(timerProvider, (_, __) => _watch?.stateChanged());
      ref.listenManual(micRefusedProvider, (_, __) => _watch?.stateChanged());
      ref.listenManual(
          playlistPlayerProvider, (_, __) => _watch?.stateChanged());
      ref.listenManual(settingsProvider, (_, __) => _watch?.stateChanged());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ModalRoute.isCurrent registers a dependency: push/pop changes readiness.
    ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _watch?.stateChanged();
    });
  }

  @override
  void dispose() {
    _watch?.dispose();
    super.dispose();
  }

  /// The tabs that lead to another one. With their callbacks they can't be
  /// constant like the rest, so they are built once: a rebuild of the shell,
  /// as on every beep, stops at them too.
  late final Widget _timerTab = HomeScreen(onShowDrills: _showDrills);
  late final Widget _settingsTab =
      SettingsScreen(onOpenTimerSetup: _showTimerSetup);

  /// The drill's name on the Timer tab: to the saved drills, where that
  /// drill has the checkmark. Not during a run, see [openTimerSetup].
  void _showDrills() {
    if (ref.read(runInProgressProvider)) return;
    ref.read(drillsSectionProvider.notifier).state = DrillsSection.drills;
    _select(_drillsTab);
  }

  /// Timer setup from the Settings tab. It belongs to the Timer tab, so
  /// that is what is there when it closes.
  void _showTimerSetup() {
    _select(0);
    openTimerSetup(context, ref);
  }

  /// Says that a shared drill or playlist is saved and shows it in its
  /// list. From the Timer tab it only goes there while that tab has nothing
  /// to show: a finished result stays in view, and so does the timer under
  /// its open Timer setup.
  void _onImported(ImportPlan saved) {
    if (!mounted) return;
    final isDrill = saved is DrillImportPlan;
    showSnack(
      context,
      context.tr(
        isDrill ? 'import.savedDrill' : 'import.savedPlaylist',
        args: {'name': saved.name},
      ),
    );
    final covered = ModalRoute.of(context)?.isCurrent == false;
    if (ref.read(runInProgressProvider) ||
        (_index == 0 &&
            (covered || ref.read(timerProvider).phase != TimerPhase.idle))) {
      return;
    }
    ref.read(drillsSectionProvider.notifier).state =
        isDrill ? DrillsSection.drills : DrillsSection.playlists;
    _select(_drillsTab);
  }

  void _onImportFailed() {
    if (mounted) showSnack(context, context.tr('import.failed'));
  }

  void _select(int index) {
    if (index == _index) return;
    if (_index == 0) ref.read(timerProvider.notifier).clearError();
    setState(() => _index = index);
    _watch?.stateChanged();
  }

  @override
  Widget build(BuildContext context) {
    // A playlist that starts playing brings its tab along: PLAY is tapped
    // on the Drills tab, and START is on this one.
    ref.listen(playlistPlayerProvider.select((s) => s?.playId), (_, playId) {
      if (playId != null) _select(0);
    });
    final flashTick = ref.watch(timerProvider.select((s) => s.flashTick));
    final visualFlash =
        ref.watch(settingsProvider.select((s) => s.visualFlash));
    final inProgress = ref.watch(runInProgressProvider);
    final showVideo = clipAudioAvailableOn(defaultTargetPlatform);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // With no app bar on the Timer tab nothing else styles the system bars,
    // so pin them to the theme: the Android navigation bar continues the
    // tab bar's surface instead of sitting under it in the wrong shade.
    final iconBrightness = theme.brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    final systemBars = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: theme.brightness,
      systemNavigationBarColor: scheme.surfaceContainer,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarDividerColor: scheme.surfaceContainer,
    );

    final shell = PopScope<Object?>(
      // System back on another tab returns to the timer; on the timer it
      // leaves the app as usual. A pushed page (Review, calibration) sits
      // above this route and pops first.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars,
        child: FlashOverlay(
          trigger: flashTick,
          enabled: visualFlash,
          reducedMotion: reducedMotionOf(context),
          child: Scaffold(
            body: IndexedStack(
              index: _index,
              children: [
                _timerTab,
                const CustomDrillsScreen(),
                if (showVideo) const VideoScreen(),
                const HistoryScreen(),
                _settingsTab,
              ],
            ),
            bottomNavigationBar: AbsorbPointer(
              absorbing: inProgress,
              child: AnimatedOpacity(
                opacity: inProgress ? 0.38 : 1,
                duration: motion(context, kMotionMedium),
                child: AppNavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: _select,
                  showVideo: showVideo,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return DrillImportHost(
      onSaved: _onImported,
      onFailed: _onImportFailed,
      child: shell,
    );
  }
}
