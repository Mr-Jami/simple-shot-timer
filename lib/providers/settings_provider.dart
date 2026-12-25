// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/custom_drill.dart';
import '../models/drill_config.dart';
import 'providers.dart';

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    return ref.read(settingsServiceProvider).load();
  }

  Future<void> update(AppSettings Function(AppSettings) updater) async {
    final next = updater(state);
    state = next;
    await ref.read(settingsServiceProvider).save(next);
  }

  /// Loads a saved drill: only the drill-configuration fields change (the
  /// sensitivity is one of them), every other setting keeps its value
  /// (issue #24). Which drill it was is stored with them, in the same step
  /// (issue #112).
  Future<void> applyDrill(CustomDrill drill) => update(
        (s) => drill.config.applyTo(s).copyWith(drillId: drill.id),
      );

  /// Forgets that the drill [id] was applied, because it is being deleted.
  /// The settings stay. Nothing is written when another drill was applied.
  Future<void> forgetDrill(int id) async {
    if (state.drillId != id) return;
    await update((s) => s.copyWith(clearDrillId: true));
  }

  /// What a drill control of the Settings tab does: [change] gets the drill
  /// as the settings have it now, and its answer is stored. Every other
  /// setting keeps its value.
  Future<void> updateDrill(DrillConfigChange change) =>
      update((s) => change(DrillConfig.fromSettings(s)).applyTo(s));

  /// "Reset settings only": defaults again, custom drills kept. With
  /// [keepHistoryCap], "Keep most recent" stays as it is too: see
  /// `SettingsService.reset`.
  Future<void> reset({bool keepHistoryCap = false}) async {
    final historyCap = state.historyCap;
    await ref
        .read(settingsServiceProvider)
        .reset(keepHistoryCap: keepHistoryCap);
    state = keepHistoryCap
        ? const AppSettings().copyWith(historyCap: historyCap)
        : const AppSettings();
  }

  /// Preferences half of "Delete all data and settings": defaults again and
  /// the custom drills gone too. The caller deletes the saved strings and
  /// invalidates `customDrillsProvider`, which still holds the old list.
  /// False when the prefs write failed; the state is left alone then, since
  /// the old settings would be back on the next launch.
  Future<bool> deleteAll() async {
    final cleared = await ref.read(settingsServiceProvider).clear();
    if (cleared) state = const AppSettings();
    return cleared;
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
