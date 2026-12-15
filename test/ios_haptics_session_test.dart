// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS enables recording haptics before activating the session', () {
    // Linux CI checks the Swift setup order, not physical vibration.
    final source = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    final configure = RegExp(
      r'^  private static func configureAudioSession\([\s\S]*?^  }',
      multiLine: true,
    ).firstMatch(source);
    expect(configure, isNotNull, reason: 'Missing configureAudioSession');
    final body = configure![0]!.replaceAll(
      RegExp(r'/\*[\s\S]*?\*/|//[^\r\n]*'),
      ' ',
    );

    final category = body.indexOf('try session.setCategory(');
    final haptics = RegExp(
      r'^\s*try\??\s+session\.setAllowHapticsAndSystemSoundsDuringRecording\s*\(\s*true\s*\)',
      multiLine: true,
    ).firstMatch(body);
    final activation = body.indexOf('try session.setActive(true)');

    expect(category, isNonNegative, reason: 'Missing session category setup');
    expect(haptics, isNotNull, reason: 'Recording haptics must be enabled');
    expect(activation, isNonNegative, reason: 'Missing session activation');
    expect(haptics!.start, greaterThan(category));
    expect(haptics.end, lessThan(activation));
  });
}
