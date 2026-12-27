// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/mic_access_provider.dart';
import '../providers/providers.dart';
import '../providers/settings_provider.dart';
import '../services/pcm_source.dart';
import '../utils/failures.dart';
import '../utils/slider_units.dart';
import '../widgets/fitted_title.dart';
import '../widgets/mic_level_meter.dart';
import '../widgets/mic_refused_panel.dart';
import '../widgets/notice_panel.dart';
import '../widgets/settings_slider.dart';

/// Live microphone meter used to dial in sensitivity without running a string.
/// Make noise at the source you intend to detect (clap, gunshot at the range)
/// and adjust the sensitivity slider until the red line sits just below the
/// expected peak.
class MicTestScreen extends ConsumerStatefulWidget {
  const MicTestScreen({super.key});

  @override
  ConsumerState<MicTestScreen> createState() => _MicTestScreenState();
}

class _MicTestScreenState extends ConsumerState<MicTestScreen> {
  Timer? _ticker;
  double _level = 0;
  double _peakHold = 0;
  DateTime _peakAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _dominantFreqHz;
  double _dominantFreqStrength = 0;
  bool _failed = false;
  Future<void> Function()? _release;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (_release != null) return;
    final detector = ref.read(shotDetectorProvider);
    final owner = Object();
    _release = () => detector.release(owner);
    final settings = ref.read(settingsProvider);
    try {
      await detector.startMonitoring(
        owner: owner,
        bandFilterEnabled: settings.bandFilterEnabled,
        bandLowHz: settings.bandLowHz,
        bandHighHz: settings.bandHighHz,
      );
    } on MicPermissionDenied {
      _release = null;
      if (!mounted) return;
      setState(() => _failed = false);
      _answered(allowed: false);
      return;
    } catch (error, stack) {
      logFailure('Starting the microphone', error, stack);
      _release = null;
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    setState(() => _failed = false);
    _answered(allowed: true);
    _ticker = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final lvl = detector.lastPeak;
      setState(() {
        _level = lvl;
        _dominantFreqHz = detector.lastDominantFreqHz;
        _dominantFreqStrength = detector.lastDominantFreqStrength;
        if (lvl > _peakHold ||
            DateTime.now().difference(_peakAt) >
                const Duration(milliseconds: 1500)) {
          _peakHold = lvl;
          _peakAt = DateTime.now();
        }
      });
    });
  }

  void _answered({required bool allowed}) =>
      ref.read(micRefusedProvider.notifier).answered(allowed: allowed);

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_release?.call());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final threshold = settings.detectionThreshold;
    // This page listens for as long as it is open, so it picks up where it
    // was refused once the microphone is allowed in the settings.
    ref.listen(micRefusedProvider, (_, refused) {
      if (!refused) _start();
    });
    return Scaffold(
      appBar: AppBar(title: FittedTitle(context.tr('micTest.title'))),
      // Scrolls: with the panel on top, a short screen has no room for all.
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const MicRefusedPanel(),
              // This page has no Start of its own to tap again.
              NoticePanel(
                icon: Icons.error_outline,
                text: _failed ? context.tr('errors.micStartFailed') : null,
                actionLabel: context.tr('common.tryAgain'),
                onAction: _start,
              ),
              Text(context.tr('micTest.instruction')),
              const SizedBox(height: 24),
              MicLevelMeter(level: _level, threshold: threshold, height: 22),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('micTest.peakHold',
                          args: {'percent': (_peakHold * 100).round()}),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      context.tr('micTest.threshold',
                          args: {'percent': (threshold * 100).round()}),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _FrequencyReadout(
                freqHz: _dominantFreqHz,
                strength: _dominantFreqStrength,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final audio = ref.read(audioServiceProvider);
                    final volume = ref.read(settingsProvider).beepVolume;
                    audio.playStartBeep(volume: volume);
                  },
                  icon: const Icon(Icons.graphic_eq),
                  label: Text(context.tr('micTest.playTestBeep')),
                ),
              ),
              const SizedBox(height: 32),
              SettingsIntSlider(
                label: context.tr('micTest.sensitivity'),
                value: settings.sensitivityPercent,
                min: 0,
                max: 100,
                step: 1,
                unit: percentUnit,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => notifier.update(
                  (c) => c.copyWith(sensitivityPercent: v),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('micTest.tip'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FrequencyReadout extends StatelessWidget {
  const _FrequencyReadout({required this.freqHz, required this.strength});

  final double? freqHz;
  final double strength;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faded = strength < 0.001 || freqHz == null;
    final color = faded
        ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
        : theme.colorScheme.onSurface;
    final text = freqHz == null
        ? context.tr('micTest.freqIdle')
        : context.tr(
            'micTest.freqReading',
            args: {'hz': freqHz!.toStringAsFixed(0)},
          );
    return Row(
      children: [
        Icon(Icons.equalizer, size: 18, color: color),
        const SizedBox(width: 8),
        Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: color)),
      ],
    );
  }
}
