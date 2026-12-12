// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import '../providers/settings_provider.dart';
import '../providers/timer_provider.dart';
import '../services/video/clip_audio_source.dart';
import '../services/watch_link.dart';
import '../utils/motion.dart';
import '../widgets/app_navigation_bar.dart';
import '../widgets/flash_overlay.dart';
import 'custom_drills_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'video_screen.dart';

/// Five-tab shell: Timer, Drills, Video, History, Settings. Video shows
/// only where clips can be read (Android, until the iOS decoder exists).
///
/// The bar is inert while a string is in progress (greyed, not hidden) so a
/// stray tap near STOP does nothing and nothing on screen moves. Leaving the
/// Timer tab lets a finished result collapse back to idle, the same rule as
/// pushing a detail page from it. The beep flash covers the whole shell,
/// bar included.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _index = 0;
  WatchLink? _watch;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _watch = WatchLink(
        read: () => ref.read(timerProvider),
        runKeepAwake: () =>
            ref.read(settingsProvider).keepScreenAwake &&
            (ref.read(timerProvider).phase == TimerPhase.running ||
                ref.read(timerProvider).phase == TimerPhase.countdown),
        start: () => ref
            .read(timerProvider.notifier)
            .start(allowed: () => _watch!.ready()),
        stop: () => ref.read(timerProvider.notifier).stop(),
        canStart: () => ref.read(timerProvider.notifier).canStart,
        screenReady: () =>
            mounted &&
            _index == 0 &&
            (ModalRoute.of(context)?.isCurrent ?? false),
      );
      // listenManual is owned by this ConsumerState and closed on unmount.
      ref.listenManual(timerProvider, (_, __) => _watch?.stateChanged());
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

  void _select(int index) {
    if (index == _index) return;
    if (_index == 0) ref.read(timerProvider.notifier).resetIfFinished();
    setState(() => _index = index);
    _watch?.stateChanged();
  }

  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(timerProvider.select((s) => s.phase));
    final flashTick = ref.watch(timerProvider.select((s) => s.flashTick));
    final visualFlash =
        ref.watch(settingsProvider.select((s) => s.visualFlash));
    final inProgress =
        phase == TimerPhase.running || phase == TimerPhase.countdown;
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

    return PopScope<Object?>(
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
                const HomeScreen(),
                const CustomDrillsScreen(),
                if (showVideo) const VideoScreen(),
                const HistoryScreen(),
                const SettingsScreen(),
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
  }
}
