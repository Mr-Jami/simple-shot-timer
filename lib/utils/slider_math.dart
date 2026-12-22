// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

/// Rounds [raw] to the nearest multiple of [step], clamped to [min, max].
int clampToStep(num raw, {required int min, required int max, required int step}) {
  // In doubles: a typed number of twenty digits arrives as the largest
  // integer, and an integer product would wrap around to a negative one.
  final snapped = (raw / step).roundToDouble() * step;
  return snapped.clamp(min, max).toInt();
}

/// Double variant of [clampToStep] for fraction-valued sliders.
double clampToStepDouble(
  num raw, {
  required double min,
  required double max,
  required double step,
}) {
  final snapped = (raw / step).round() * step;
  return snapped.clamp(min, max);
}

/// Like [clampToStep], but with a magnetic pull: values landing within
/// [tolerance] of a multiple of [magnet] snap onto that multiple, so drags
/// settle on round values without losing the finer [step] resolution
/// elsewhere. See issue #14.
int softSnap(
  num raw, {
  required int min,
  required int max,
  required int step,
  required int magnet,
  int tolerance = 150,
}) {
  final stepped = clampToStep(raw, min: min, max: max, step: step);
  final nearest = (stepped / magnet).round() * magnet;
  if ((stepped - nearest).abs() <= tolerance) {
    return nearest.clamp(min, max);
  }
  return stepped;
}
