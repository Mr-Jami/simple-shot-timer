// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n/app_localizations.dart';
import '../models/app_settings.dart';
import '../models/drill_config.dart';
import '../models/enums.dart';
import '../providers/custom_drills_provider.dart';
import '../providers/drill_playlists_provider.dart';
import '../providers/history_provider.dart';
import '../providers/playlist_player_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/timer_provider.dart';
import '../providers/video_providers.dart';
import '../services/export_service.dart';
import '../utils/legal.dart';
import '../utils/slider_units.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/settings_slider.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/tab_header.dart';
import 'detection_settings_screen.dart';
import 'undo_flows.dart';

/// Subtitle of the "Shot detection" row, so the values that matter are
/// visible without opening the page.
String _detectionSummary(BuildContext context, AppSettings s) =>
    s.bandFilterEnabled
        ? context.tr('settings.detectionSummaryBand', args: {
            'sensitivity': s.sensitivityPercent,
            'low': s.bandLowHz,
            'high': s.bandHighHz,
          })
        : context.tr('settings.detectionSummaryNoBand', args: {
            'sensitivity': s.sensitivityPercent,
          });

/// What is set once and stays. Calibration lives one level down in
/// [DetectionSettingsScreen]; saved drills have a tab of their own. What
/// changes between strings is set up on the Timer tab (issue #115): the
/// first row leads there.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.onOpenTimerSetup});

  /// Goes to the Timer tab and opens Timer setup there.
  final VoidCallback? onOpenTimerSetup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final playlistPlaying =
        ref.watch(playlistPlayerProvider.select((p) => p != null));
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          TabHeader(title: context.tr('settings.title')),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                ListTile(
                  // A playlist decides the setup, and a change would end it.
                  enabled: !playlistPlaying,
                  leading: const Icon(Icons.timer_outlined),
                  title: Text(context.tr('setup.title')),
                  subtitle: Text(
                    playlistPlaying
                        ? context.tr('setup.playlistPlaying')
                        : DrillConfig.fromSettings(s)
                            .chipLabels(context)
                            .join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOpenTimerSetup,
                ),
                SettingsSection(context.tr('settings.section.beep')),
                SettingsDoubleSlider(
                  label: context.tr('settings.volume'),
                  value: s.beepVolume,
                  min: 0,
                  max: 1,
                  step: 0.05,
                  unit: fractionPercentUnit,
                  onChanged: (v) =>
                      notifier.update((c) => c.copyWith(beepVolume: v)),
                ),
                SwitchListTile(
                  title: Text(context.tr('settings.visualFlash')),
                  value: s.visualFlash,
                  onChanged: (v) =>
                      notifier.update((c) => c.copyWith(visualFlash: v)),
                ),
                SwitchListTile(
                  title: Text(context.tr('settings.hapticOnBeep')),
                  value: s.hapticOnBeep,
                  onChanged: (v) =>
                      notifier.update((c) => c.copyWith(hapticOnBeep: v)),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.graphic_eq),
                  title: Text(context.tr('settings.section.shotDetection')),
                  subtitle: Text(_detectionSummary(context, s)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DetectionSettingsScreen(),
                    ),
                  ),
                ),
                SettingsSection(context.tr('settings.section.display')),
                SwitchListTile(
                  title: Text(context.tr('settings.keepScreenAwake')),
                  value: s.keepScreenAwake,
                  onChanged: (v) =>
                      notifier.update((c) => c.copyWith(keepScreenAwake: v)),
                ),
                ListTile(
                  title: Text(context.tr('settings.theme')),
                  trailing: DropdownButton<AppThemeMode>(
                    value: s.themeMode,
                    onChanged: (v) {
                      if (v != null) {
                        notifier.update((c) => c.copyWith(themeMode: v));
                      }
                    },
                    items: [
                      for (final m in AppThemeMode.values)
                        DropdownMenuItem(
                            value: m, child: Text(m.labelFor(context))),
                    ],
                  ),
                ),
                SettingsSection(context.tr('settings.section.language')),
                ListTile(
                  title: Text(context.tr('settings.language')),
                  trailing: DropdownButton<String?>(
                    value: s.localeCode,
                    onChanged: (v) {
                      if (v == null) {
                        notifier
                            .update((c) => c.copyWith(clearLocaleCode: true));
                      } else {
                        notifier.update((c) => c.copyWith(localeCode: v));
                      }
                    },
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(context.tr('settings.languageSystem')),
                      ),
                      for (final l in kSupportedAppLocales)
                        DropdownMenuItem<String?>(
                          value: l.code,
                          child: Text(l.displayName),
                        ),
                    ],
                  ),
                ),
                SettingsSection(context.tr('settings.section.history')),
                const _KeepMostRecent(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Text(
                    context.tr('settings.historyHint'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                // Destructive, rare, and last: a text button at the end of the
                // page rather than an icon next to Back.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Center(
                    child: TextButton.icon(
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: Text(context.tr('settings.deleteAllData')),
                      style:
                          TextButton.styleFrom(foregroundColor: scheme.error),
                      onPressed: () => _confirmDeleteAll(context, ref),
                    ),
                  ),
                ),
                const _Credits(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One entry point for both wipes: deleting everything is the headline,
  /// restoring default settings while keeping strings and drills is the
  /// milder way out of the same dialog.
  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final scheme = Theme.of(context).colorScheme;
    final choice = await showDialog<_WipeChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('settings.deleteAllConfirmTitle')),
        content: Text(context.tr('settings.deleteAllConfirmBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _WipeChoice.settingsOnly),
            child: Text(context.tr('settings.resetSettingsOnly')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, _WipeChoice.everything),
            child: Text(context.tr('common.deleteAll')),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case _WipeChoice.settingsOnly:
        final settings = ref.read(settingsProvider.notifier);
        final keepHistoryCap = await _defaultCapCostsStrings(ref);
        await settings.reset(keepHistoryCap: keepHistoryCap);
      case _WipeChoice.everything:
        // Resolved before the wipe: the language may reset with it, and the
        // context may be gone afterwards.
        final messenger = ScaffoldMessenger.of(context);
        final done = context.tr('settings.deleteAllDone');
        final failed = context.tr('settings.deleteAllFailed');
        var deleted = false;
        // An Undo for a deleted string that still shows would bring nothing
        // back.
        messenger.clearSnackBars();
        try {
          await ref.read(historyProvider.notifier).deleteAll();
          // A string that could not be saved is on the Timer tab only.
          if (ref.read(timerProvider).phase == TimerPhase.finished) {
            ref.read(timerProvider.notifier).reset();
          }
          await ExportService().deleteExports();
          await ref.read(videoWorkDirProvider).deleteAll();
          deleted = await ref.read(settingsProvider.notifier).deleteAll();
        } on Exception {
          // Reported below; a partial wipe must not pass for a full one.
        } finally {
          ref.invalidate(customDrillsProvider);
          ref.invalidate(drillPlaylistsProvider);
        }
        messenger.showSnackBar(
          SnackBar(content: Text(deleted ? done : failed)),
        );
      case null:
        break;
    }
  }

  /// Whether "Keep most recent" at its default would cost strings: it is
  /// set higher now, and more strings are saved than the default keeps.
  /// "Reset settings only" promises to keep the strings, and with the
  /// default back the next new string would delete those above it without
  /// a question (issue #123).
  Future<bool> _defaultCapCostsStrings(WidgetRef ref) async {
    final byDefault = const AppSettings().historyCap;
    if (ref.read(settingsProvider).historyCap <= byDefault) return false;
    try {
      return await ref.read(historyProvider.notifier).countAbove(byDefault) >
          0;
    } on Exception {
      // Not known, so the value that deletes nothing stays.
      return true;
    }
  }
}

enum _WipeChoice { settingsOnly, everything }

/// "Keep most recent": how many strings History holds.
///
/// A value below the number of saved strings costs the oldest of them, so
/// it is asked about first, when the change has ended (issue #123). Until
/// then the value is held here and not stored: a string that is saved
/// while the slider moves or the question is open still prunes History
/// with the value from before.
class _KeepMostRecent extends ConsumerStatefulWidget {
  const _KeepMostRecent();

  @override
  ConsumerState<_KeepMostRecent> createState() => _KeepMostRecentState();
}

class _KeepMostRecentState extends ConsumerState<_KeepMostRecent> {
  /// Where a change has got to that is not stored yet.
  int? _pending;

  /// Counts the changes: one that waits for an answer gives up when
  /// another has begun since.
  var _changes = 0;

  @override
  Widget build(BuildContext context) {
    final stored = ref.watch(settingsProvider.select((s) => s.historyCap));
    return SettingsIntSlider(
      label: context.tr('settings.historyKeepMostRecent'),
      value: _pending ?? stored,
      min: AppSettings.historyCapMin,
      max: AppSettings.historyCapMax,
      step: 50,
      unit: countUnit,
      display: (v) =>
          context.tr('settings.historyStringsValue', args: {'count': v}),
      onChanged: (v) => setState(() {
        _changes++;
        _pending = v;
      }),
      onChangeEnd: _settle,
    );
  }

  /// Stores [cap], the value a change has ended on. Below the number of
  /// saved strings the question comes first, and the oldest strings go
  /// with its answer, not at some later save. Without a yes the slider is
  /// back where it was.
  Future<void> _settle(int cap) async {
    final change = ++_changes;
    bool overtaken() => change != _changes;
    // The slider shows the stored value again: the one from before, or
    // the new one once it is stored.
    void showStored() {
      if (mounted && !overtaken()) setState(() => _pending = null);
    }

    final stored = ref.read(settingsProvider).historyCap;
    if (cap == stored) {
      // Let go where it was picked up: nothing is asked about a value
      // that is in use already.
      showStored();
      return;
    }
    final settings = ref.read(settingsProvider.notifier);
    final history = ref.read(historyProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tr('settings.historyPruneFailed');

    var surplus = 0;
    try {
      surplus = await history.countAbove(cap);
    } on Exception {
      // Not known. A higher value deletes nothing the stored one would
      // not delete; a lower one is not taken unasked.
      if (cap < stored) {
        if (!overtaken()) showInPlace(messenger, failed);
        showStored();
        return;
      }
    }
    if (!mounted || overtaken()) return;

    if (surplus > 0) {
      final delete = await confirmDialog(
        context,
        title: context.tr('settings.historyPruneTitle'),
        body: context.tr('settings.historyPruneBody', args: {'count': surplus}),
        confirmLabel: context.tr('common.delete'),
        destructive: true,
      );
      if (!delete) {
        showStored();
        return;
      }
      // An Undo that still shows would bring back a string older than
      // the ones that stay.
      messenger.clearSnackBars();
      try {
        await history.prune(cap);
      } on Exception {
        showInPlace(messenger, failed);
        showStored();
        return;
      }
    }
    // update() sets the new value within the call: the slider finds it
    // there when it lets go of its own, and does not jump back.
    final written = settings.update((c) => c.copyWith(historyCap: cap));
    showStored();
    await written;
  }
}

class _Credits extends StatelessWidget {
  const _Credits();

  /// Opens the policy in an in-app browser (Safari view / Custom Tab), so
  /// Back returns straight to Settings.
  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final uri = privacyPolicyUri(Localizations.localeOf(context).languageCode);
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } on Exception {
      // Reported below, like a `false` result.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          context.tr('settings.linkOpenFailed', args: {'url': uri}),
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      letterSpacing: 1,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          final version = snapshot.data?.version;
          final suffix = version == null ? '' : '  •  v$version';
          return Column(
            children: [
              Text('$kCopyrightNotice$suffix', style: style),
              // The GPLv3 "Appropriate Legal Notices": copyright, no
              // warranty and the license texts, one tap away.
              TextButton(
                style: TextButton.styleFrom(
                  textStyle: theme.textTheme.bodySmall,
                ),
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: context.tr('app.title'),
                  applicationVersion: version,
                  applicationLegalese: '$kCopyrightNotice\n\n'
                      '${context.tr('settings.legalese', args: {
                        'url': kSourceUrl,
                      })}',
                ),
                child: Text(context.tr('settings.openSource')),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  textStyle: theme.textTheme.bodySmall,
                ),
                onPressed: () => _openPrivacyPolicy(context),
                child: Text(context.tr('settings.privacyPolicy')),
              ),
            ],
          );
        },
      ),
    );
  }
}
