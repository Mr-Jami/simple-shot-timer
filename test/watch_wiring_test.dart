// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Source contracts only: these do not prove rendered layout or Dynamic Type.
  test('one Help sheet and inline tip leave the gesture on the guarded timer', () {
    final watch = File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
    expect(watch, contains(r'.sheet(isPresented: $model.helpPresented)'));
    expect(watch, contains('if model.showDoubleTapTip'));
    expect(watch, contains('Text("Try Double Tap").font(.headline)\n                            .frame(maxWidth: .infinity, alignment: .center)\n                            .multilineTextAlignment(.center)'));
    expect(watch.indexOf('ForEach(model.resultLines'), lessThan(watch.indexOf('if model.showDoubleTapTip')));
    expect(watch.indexOf('if model.showDoubleTapTip'), lessThan(watch.indexOf('Label("Help"')));
    expect(watch, contains('Button("Got it") { model.dismissDoubleTapTip() }'));
    expect(watch, contains('Button("Learn how")'));
    expect(watch, contains('scrollTo("doubleTap", anchor: .top)'));
    expect(watch, contains('struct WatchHelpView: View'));
    expect(watch, isNot(contains('Button("Close Help")')));
    expect(watch, isNot(contains('@Environment(\\.dismiss)')));
    expect(watch, contains('}.buttonStyle(.plain).padding(.top, 16).padding(.bottom, 8)'));
    expect(watch, contains('VStack(spacing: 6)'));
    expect('.handGestureShortcut'.allMatches(watch).length, 1);
    final help = watch.substring(watch.indexOf('struct WatchHelpView: View'));
    expect(help, isNot(contains('model.send')));
    expect(help, isNot(contains('performPrimaryAction')));
  });
  test('status reserves stable primary control space', () {
    final watch =
        File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
    expect(watch, isNot(contains('Text("Shot Timer")')));
    final view = watch.substring(watch.indexOf('struct WatchTimerView:'));
    expect(view, isNot(contains('Keep iPhone unlocked')));
    expect(watch, contains('HStack(spacing: 6)'));
    expect(watch, contains('ProgressView().controlSize(.small)'));
    expect(watch, contains('Text(model.status)'));
    expect(watch, contains('.font(.title3.weight(.semibold))'));
    expect(watch, contains('.font(.title2.weight(.bold))'));
    expect(watch, contains('Color(red: 1, green: 0.75, blue: 0)'));
    expect(watch, contains('["READY TO TIME SHOTS", "FINISHED"].contains(model.status)'));
    expect(watch, isNot(contains('STRING COMPLETE')));
    expect(watch, contains('Color.white.opacity(0.7)'));
    expect(watch, contains('.frame(minHeight: statusHeight, alignment: .top)'));
    expect(watch, contains('private var statusHeight: CGFloat = 36'));
    expect(watch, contains('.frame(width: 16, height: 16)'));
    expect(watch, contains('.lineLimit(isContextualStatus ? nil : 1)'));
    expect(watch, contains('.minimumScaleFactor(0.7)'));
    expect(watch, contains('.layoutPriority(1)'));
    expect(watch, contains('@ScaledMetric(relativeTo: .title2)'));
    expect(watch, isNot(contains('ignoresSafeArea')));
    expect(watch, isNot(contains('.offset(')));
  });
  test('in-app toolbar logo is absent but launcher icon remains', () {
    final watch =
        File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
    expect(watch, isNot(contains('NavigationStack')));
    expect(watch, isNot(contains('.toolbar')));
    expect(watch, isNot(contains('WatchBrand')));
    expect(watch, isNot(contains('Image("AppIcon")')));
    expect(File('ios/ShotTimerWatch/Assets.xcassets/AppIcon.appiconset/Contents.json')
        .existsSync(), isTrue);
  });
  test('native companion is wired to Flutter and immediate WC messages', () {
    final phone = File('ios/Runner/WatchBridge.swift').readAsStringSync();
    final watch =
        File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
    expect(phone, contains('invokeMethod("command"'));
    expect(phone, contains('isProtectedDataAvailable'));
    expect(watch, contains('.handGestureShortcut(.primaryAction)'));
    expect(watch, contains('sendMessage'));
    expect(watch, contains('model.performPrimaryAction()'));
    expect(watch, contains('.disabled(!model.canPerformPrimaryAction)'));
    expect(watch, contains('model.primaryAction == "stop" ? "STOP" : "START"'));
    expect(watch,
        contains('model.primaryAction == "stop" ? Color.red : Color.white'));
    expect(watch,
        contains('model.primaryAction == "stop" ? Color.white : Color.black'));
    expect(watch, contains('ProgressView().controlSize(.small)'));
    expect(watch, contains('Results (stale)'));
    expect(watch, isNot(contains('if !model.resultLines.isEmpty')));
    expect(watch, contains('if model.resultsAreStale'));
    expect(watch, contains('ForEach(model.resultLines, id: \\.self)'));
    expect(watch, isNot(contains('model.metric(')));
    expect(watch, contains('if model.showRetry'));
    expect(watch, contains('Button("Retry Connection")'));
    expect(watch, isNot(contains('Button("Refresh")')));
    expect(
        watch, isNot(contains('Watch click = accepted, not the start beep.')));
    for (final obsolete in ['"Again"', '"Done"', '"Cancel"', '.green']) {
      expect(watch, isNot(contains(obsolete)));
    }
    expect(watch, isNot(contains('transferUserInfo')));
  });
}
