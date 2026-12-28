// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/widgets.dart';

import '../utils/slider_units.dart';
import '../utils/time_format.dart';
import 'app_localizations.dart';

/// Values with a unit as the app's language writes them: "6.49s", and
/// "6.49с" in Russian (issue #132).
///
/// The units are in the translation files, `unit.seconds` and the others.
/// Spelled out in the code, one of them would show in every language.
extension UnitsX on BuildContext {
  /// [ms] in seconds, or "--" where there is no time.
  String seconds(int? ms, {int decimals = 2}) => ms == null
      ? '--'
      : tr('unit.seconds',
          args: {'value': formatSeconds(ms, decimals: decimals)});

  /// Seconds for a slider or a typed value, held in ms unless [divisor]
  /// says otherwise.
  ScaledIntUnit secondsUnit({int divisor = 1000, int decimals = 1}) =>
      ScaledIntUnit(
        divisor: divisor,
        decimals: decimals,
        suffix: _suffix('unit.seconds'),
      );

  ScaledIntUnit get millisecondsUnit =>
      ScaledIntUnit(suffix: _suffix('unit.milliseconds'));

  HertzUnit get hertzUnit => HertzUnit(
        suffix: _suffix('unit.hertz'),
        kiloSuffix: _suffix('unit.kilohertz'),
      );

  /// What the unit [key] puts after a value, a leading space included.
  String _suffix(String key) => tr(key, args: const {'value': ''});
}
