// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/enums.dart';

/// Every drill field differs from the defaults so a copy that forgot one
/// would show up in the assertions below.
const _drill = AppSettings(
  drillMode: DrillMode.par,
  delayMode: DelayMode.fixed,
  fixedDelayMs: 3300,
  randomDelayMinMs: 700,
  randomDelayMaxMs: 5200,
  parDurationMs: 1800,
  parRepeatCount: 4,
  parIntervalMs: 2500,
  stageDurationMs: 90000,
  sensitivityPercent: 42,
);

/// Non-drill fields set away from their defaults, so `applyTo` can be checked
/// for leaving them alone.
const _other = AppSettings(
  echoFilterMs: 120,
  bandFilterEnabled: false,
  bandLowHz: 450,
  bandHighHz: 8000,
  beepVolume: 0.35,
  audioLatencyOffsetMs: 80,
  keepScreenAwake: false,
  visualFlash: false,
  hapticOnBeep: true,
  themeMode: AppThemeMode.dark,
  historyCap: 100,
  localeCode: 'de',
);

/// One mutation per drill field, used to prove each one takes part in
/// equality and in `applyTo`.
final _singleFieldEdits = <String, AppSettings Function(AppSettings)>{
  'drillMode': (s) => s.copyWith(drillMode: DrillMode.stage),
  'delayMode': (s) => s.copyWith(delayMode: DelayMode.instant),
  'fixedDelayMs': (s) => s.copyWith(fixedDelayMs: s.fixedDelayMs + 100),
  'randomDelayMinMs': (s) =>
      s.copyWith(randomDelayMinMs: s.randomDelayMinMs + 100),
  'randomDelayMaxMs': (s) =>
      s.copyWith(randomDelayMaxMs: s.randomDelayMaxMs + 100),
  'parDurationMs': (s) => s.copyWith(parDurationMs: s.parDurationMs + 100),
  'parRepeatCount': (s) => s.copyWith(parRepeatCount: s.parRepeatCount + 1),
  'parIntervalMs': (s) => s.copyWith(parIntervalMs: s.parIntervalMs + 100),
  'stageDurationMs': (s) =>
      s.copyWith(stageDurationMs: s.stageDurationMs + 1000),
  'sensitivityPercent': (s) =>
      s.copyWith(sensitivityPercent: s.sensitivityPercent + 1),
};

void main() {
  group('DrillConfig.fromSettings', () {
    test('copies every drill field', () {
      final c = DrillConfig.fromSettings(_drill);
      expect(c.drillMode, DrillMode.par);
      expect(c.delayMode, DelayMode.fixed);
      expect(c.fixedDelayMs, 3300);
      expect(c.randomDelayMinMs, 700);
      expect(c.randomDelayMaxMs, 5200);
      expect(c.parDurationMs, 1800);
      expect(c.parRepeatCount, 4);
      expect(c.parIntervalMs, 2500);
      expect(c.stageDurationMs, 90000);
      expect(c.sensitivityPercent, 42);
    });

    test('defaults equal a fresh AppSettings', () {
      expect(
        DrillConfig.defaults,
        DrillConfig.fromSettings(const AppSettings()),
      );
    });
  });

  group('DrillConfig.applyTo', () {
    test('leaves every non-drill field untouched', () {
      final applied = DrillConfig.fromSettings(_drill).applyTo(_other);
      expect(applied.echoFilterMs, _other.echoFilterMs);
      expect(applied.bandFilterEnabled, _other.bandFilterEnabled);
      expect(applied.bandLowHz, _other.bandLowHz);
      expect(applied.bandHighHz, _other.bandHighHz);
      expect(applied.beepVolume, _other.beepVolume);
      expect(applied.audioLatencyOffsetMs, _other.audioLatencyOffsetMs);
      expect(applied.keepScreenAwake, _other.keepScreenAwake);
      expect(applied.visualFlash, _other.visualFlash);
      expect(applied.hapticOnBeep, _other.hapticOnBeep);
      expect(applied.themeMode, _other.themeMode);
      expect(applied.historyCap, _other.historyCap);
      expect(applied.localeCode, _other.localeCode);
    });

    test('each drill field is applied', () {
      for (final entry in _singleFieldEdits.entries) {
        final edited = entry.value(_drill);
        final applied = DrillConfig.fromSettings(edited).applyTo(_drill);
        expect(
          DrillConfig.fromSettings(applied),
          DrillConfig.fromSettings(edited),
          reason: '${entry.key} was not applied',
        );
      }
    });
  });

  group('DrillConfig.copyWith (#107)', () {
    final base = DrillConfig.fromSettings(_drill);

    /// The same edits as [_singleFieldEdits], made on the drill itself.
    final edits = <String, DrillConfig Function(DrillConfig)>{
      'drillMode': (c) => c.copyWith(drillMode: DrillMode.stage),
      'delayMode': (c) => c.copyWith(delayMode: DelayMode.instant),
      'fixedDelayMs': (c) => c.copyWith(fixedDelayMs: c.fixedDelayMs + 100),
      'randomDelayMinMs': (c) =>
          c.copyWith(randomDelayMinMs: c.randomDelayMinMs + 100),
      'randomDelayMaxMs': (c) =>
          c.copyWith(randomDelayMaxMs: c.randomDelayMaxMs + 100),
      'parDurationMs': (c) => c.copyWith(parDurationMs: c.parDurationMs + 100),
      'parRepeatCount': (c) =>
          c.copyWith(parRepeatCount: c.parRepeatCount + 1),
      'parIntervalMs': (c) => c.copyWith(parIntervalMs: c.parIntervalMs + 100),
      'stageDurationMs': (c) =>
          c.copyWith(stageDurationMs: c.stageDurationMs + 1000),
      'sensitivityPercent': (c) =>
          c.copyWith(sensitivityPercent: c.sensitivityPercent + 1),
    };

    test('with nothing named it is the same drill', () {
      expect(base.copyWith(), base);
    });

    test('changes the one field it names, for every field', () {
      expect(edits.keys, _singleFieldEdits.keys);
      for (final entry in edits.entries) {
        expect(
          entry.value(base),
          DrillConfig.fromSettings(_singleFieldEdits[entry.key]!(_drill)),
          reason: '${entry.key} was not copied alone',
        );
      }
    });
  });

  group('the random delay as a range (#107)', () {
    final base = DrillConfig.fromSettings(_drill);
    (int, int) range(DrillConfig c) => (c.randomDelayMinMs, c.randomDelayMaxMs);

    test('the shortest moves alone up to the longest', () {
      expect(range(base), (700, 5200));
      expect(range(base.withRandomDelayMin(0)), (0, 5200));
      expect(range(base.withRandomDelayMin(5200)), (5200, 5200));
    });

    test('past the longest it takes the longest along', () {
      expect(range(base.withRandomDelayMin(5300)), (5300, 5300));
      expect(range(base.withRandomDelayMin(10000)), (10000, 10000));
    });

    test('the longest moves alone down to the shortest', () {
      expect(range(base.withRandomDelayMax(10000)), (700, 10000));
      expect(range(base.withRandomDelayMax(700)), (700, 700));
    });

    test('below the shortest it takes the shortest along', () {
      expect(range(base.withRandomDelayMax(600)), (600, 600));
      expect(range(base.withRandomDelayMax(0)), (0, 0));
    });

    test('nothing else of the drill changes', () {
      expect(
        base.withRandomDelayMin(9000).withRandomDelayMax(100),
        base.copyWith(randomDelayMinMs: 100, randomDelayMaxMs: 100),
      );
    });
  });

  group('DrillConfig equality', () {
    test('ignores non-drill settings', () {
      final a = DrillConfig.fromSettings(_drill);
      final b = DrillConfig.fromSettings(
        DrillConfig.fromSettings(_drill).applyTo(_other),
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('differs when any single drill field differs', () {
      final base = DrillConfig.fromSettings(_drill);
      for (final entry in _singleFieldEdits.entries) {
        final edited = DrillConfig.fromSettings(entry.value(_drill));
        expect(edited, isNot(base), reason: '${entry.key} ignored by ==');
      }
    });
  });

  group('DrillConfig serialization', () {
    test('survives a JSON round trip', () {
      final original = DrillConfig.fromSettings(_drill);
      final json = jsonEncode(original.toMap());
      final decoded = DrillConfig.fromMap(
        Map<String, Object?>.from(jsonDecode(json) as Map),
      );
      expect(decoded, original);
    });

    test('round-trips every enum value', () {
      for (final mode in DrillMode.values) {
        for (final delay in DelayMode.values) {
          final c = DrillConfig.fromSettings(
            AppSettings(drillMode: mode, delayMode: delay),
          );
          expect(DrillConfig.fromMap(c.toMap()), c);
        }
      }
    });

    test('empty map yields the defaults', () {
      expect(DrillConfig.fromMap(const {}), DrillConfig.defaults);
    });

    test('the sensitivity is stored under the settings key', () {
      expect(DrillConfig.sensitivityKey, 'sensitivity_percent');
      expect(
        DrillConfig.fromSettings(_drill).toMap()['sensitivity_percent'],
        42,
      );
    });

    test('a missing sensitivity takes the fallback, a stored one wins', () {
      // A drill saved before issue #68 has every key but the sensitivity.
      final old = DrillConfig.fromSettings(_drill).toMap()
        ..remove('sensitivity_percent');
      final decoded = DrillConfig.fromMap(old, sensitivityFallback: 63);
      expect(decoded.sensitivityPercent, 63);
      expect(
        decoded,
        DrillConfig.fromSettings(_drill.copyWith(sensitivityPercent: 63)),
      );

      expect(
        DrillConfig.fromMap(
          const {'sensitivity_percent': 8},
          sensitivityFallback: 63,
        ).sensitivityPercent,
        8,
      );
      expect(
        DrillConfig.fromMap(
          const {'sensitivity_percent': 'loud'},
          sensitivityFallback: 63,
        ).sensitivityPercent,
        63,
      );
    });

    test('the fallback touches nothing but the sensitivity', () {
      expect(
        DrillConfig.fromMap(const {}, sensitivityFallback: 63),
        DrillConfig.fromSettings(const AppSettings(sensitivityPercent: 63)),
      );
    });

    test('unknown enum names fall back to the defaults', () {
      final c = DrillConfig.fromMap(const {
        'drill_mode': 'bogus',
        'delay_mode': 42,
      });
      expect(c.drillMode, DrillConfig.defaults.drillMode);
      expect(c.delayMode, DrillConfig.defaults.delayMode);
    });

    test('non-numeric values fall back to the defaults', () {
      final c = DrillConfig.fromMap(const {'par_duration_ms': 'soon'});
      expect(c.parDurationMs, DrillConfig.defaults.parDurationMs);
    });

    test('non-finite numbers fall back instead of throwing', () {
      final c = DrillConfig.fromMap(const {
        'par_duration_ms': double.infinity,
        'stage_duration_ms': double.nan,
      });
      expect(c.parDurationMs, DrillConfig.defaults.parDurationMs);
      expect(c.stageDurationMs, DrillConfig.defaults.stageDurationMs);
    });
  });

  group('DrillConfig.beepMs', () {
    int? beepMs(AppSettings s) => DrillConfig.fromSettings(s).beepMs;

    test('is the par time, whatever follows it', () {
      const par = AppSettings(drillMode: DrillMode.par, parDurationMs: 1500);
      expect(beepMs(par), 1500);
      for (final restMs in [0, 4000]) {
        final repeated = DrillConfig.fromSettings(
          par.copyWith(parRepeatCount: 3, parIntervalMs: restMs),
        );
        expect(repeated.beepMs, 1500);
        expect(repeated.lastBeepMs, 4500 + 2 * restMs);
      }
    });

    test('is the stage time', () {
      expect(
        beepMs(const AppSettings(
          drillMode: DrillMode.stage,
          stageDurationMs: 90000,
        )),
        90000,
      );
    });

    test('is null where nothing beeps after the start', () {
      expect(beepMs(const AppSettings()), isNull);
      expect(
        beepMs(const AppSettings(drillMode: DrillMode.par, parDurationMs: 0)),
        isNull,
      );
    });
  });
}
