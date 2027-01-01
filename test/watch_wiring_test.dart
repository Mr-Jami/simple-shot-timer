// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Source contracts only: these do not prove rendered layout or Dynamic Type.
  test(
    'one Help sheet and inline tip leave the gesture on the guarded timer',
    () {
      final watch = File(
        'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
      ).readAsStringSync();
      expect(watch, contains(r'.sheet(isPresented: $model.helpPresented)'));
      expect(watch, contains('if model.showDoubleTapTip'));
      expect(
        watch,
        contains(
          'Text(tr("watch.tip")).font(.headline)\n                            .frame(maxWidth: .infinity, alignment: .center)\n                            .multilineTextAlignment(.center)',
        ),
      );
      expect(
        watch.indexOf('ForEach(model.resultLines'),
        lessThan(watch.indexOf('if model.showDoubleTapTip')),
      );
      expect(
        watch.indexOf('if model.showDoubleTapTip'),
        lessThan(watch.indexOf('Label(tr("watch.help")')),
      );
      expect(
        watch,
        contains('Button(tr("watch.gotIt")) { model.dismissDoubleTapTip() }'),
      );
      expect(watch, contains('Button(tr("watch.learn"))'));
      expect(watch, contains('scrollTo("doubleTap", anchor: .top)'));
      expect(watch, contains('struct WatchHelpView: View'));
      expect(watch, isNot(contains('Button("Close Help")')));
      expect(watch, isNot(contains('@Environment(\\.dismiss)')));
      expect(
        watch,
        contains('}.buttonStyle(.plain).padding(.top, 16).padding(.bottom, 8)'),
      );
      expect(watch, contains('VStack(spacing: 6)'));
      expect('.handGestureShortcut'.allMatches(watch).length, 1);
      final help = watch.substring(watch.indexOf('struct WatchHelpView: View'));
      expect(help, isNot(contains('model.send')));
      expect(help, isNot(contains('performPrimaryAction')));
    },
  );
  test('the watch does not add a haptic to the start acknowledgement', () {
    final watch = File('ios/ShotTimerWatch/ShotTimerWatchApp.swift')
        .readAsStringSync();
    expect(watch, isNot(contains('WKInterfaceDevice.current().play(')));
  });
  test('status reserves stable primary control space', () {
    final watch = File(
      'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
    ).readAsStringSync();
    expect(watch, isNot(contains('Text("Shot Timer")')));
    final view = watch.substring(watch.indexOf('struct WatchTimerView:'));
    expect(view, isNot(contains('Keep iPhone unlocked')));
    expect(watch, contains('HStack(spacing: 6)'));
    expect(watch, contains('ProgressView().controlSize(.small)'));
    expect(watch, contains('Text(tr(model.status))'));
    expect(watch, contains('.font(.title3.weight(.semibold))'));
    expect(watch, contains('.font(.title2.weight(.bold))'));
    expect(watch, contains('Color(red: 1, green: 0.75, blue: 0)'));
    expect(
      watch,
      contains('["watch.ready", "watch.finished"].contains(model.status)'),
    );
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
    final watch = File(
      'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
    ).readAsStringSync();
    expect(watch, isNot(contains('NavigationStack')));
    expect(watch, isNot(contains('.toolbar')));
    expect(watch, isNot(contains('WatchBrand')));
    expect(watch, isNot(contains('Image("AppIcon")')));
    expect(
      File(
        'ios/ShotTimerWatch/Assets.xcassets/AppIcon.appiconset/Contents.json',
      ).existsSync(),
      isTrue,
    );
  });
  test('Swift bridge checks command admission before dispatch to Flutter', () {
    final phone = File('ios/Runner/WatchBridge.swift').readAsStringSync();
    final receive = phone.substring(
      phone.indexOf('didReceiveMessage message:'),
    );
    final forward = receive.indexOf('invokeMethod("command"');
    expect(forward, greaterThanOrEqualTo(0));
    final beforeForward = receive.substring(0, forward);
    expect(beforeForward, contains('self.gate.reject('));
    expect(beforeForward, contains('foreground: self.foreground'));
    expect(beforeForward, contains('guard !self.pending'));
  });

  test('phone timeout and Flutter callback can only finish their own request',
      () {
    final phone = File('ios/Runner/WatchBridge.swift').readAsStringSync();
    expect(phone, contains('self.pendingID = id'));
    expect(phone, contains('self.pendingID == id && self.foreground'));
    expect(phone, contains('"id": id, "action": action'));
    final finish = phone.substring(phone.indexOf('func finish('),
        phone.indexOf('DispatchQueue.main.asyncAfter'));
    expect(finish, contains('guard self.pendingID == id else { return }'));
    expect(finish.indexOf('self.pendingID = nil'),
        greaterThan(finish.indexOf('guard self.pendingID')));
    expect(finish, contains('replyHandler(reply)'));
    expect(phone, contains('finish(nil, timedOut: true)'));
    expect(
        phone,
        contains(
            'finish(response, timedOut: Date().timeIntervalSince1970 >= deadline)'));
    expect(phone, contains('self.state["ready"] = false'));
    expect(phone, contains('"watch.noReply"'));
    final watch =
        File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
    expect(
        watch, contains('self.transportError = self.error == "watch.noReply"'));
  });

  test('Swift watch uses freshness and Help state to gate remote controls', () {
    final watch = File(
      'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
    ).readAsStringSync();
    final stop = watch.substring(
      watch.indexOf('var canStop:'),
      watch.indexOf('var canStart:'),
    );
    final start = watch.substring(
      watch.indexOf('var canStart:'),
      watch.indexOf('private let defaults:'),
    );
    for (final gate in [start, stop]) {
      expect(gate, contains('!helpPresented && active && fresh'));
      expect(gate, contains('WCSession.default.isReachable'));
    }
    expect(watch, contains('if active != oldValue { invalidateFreshness() }'));
    expect(watch, contains('sent > latestSent, sent >= validAfter'));
    expect(watch, contains('observed >= validAfter'));
  });

  test('Swift watch persists both onboarding offer and dismissal', () {
    final watch = File(
      'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
    ).readAsStringSync();
    for (final key in ['tipOfferedKey', 'tipDismissedKey']) {
      expect(watch, contains('defaults.bool(forKey: Self.$key)'));
      expect(watch, contains('defaults.set(true, forKey: Self.$key)'));
    }
  });

  test('native companion is wired to Flutter and immediate WC messages', () {
    final phone = File('ios/Runner/WatchBridge.swift').readAsStringSync();
    final watch = File(
      'ios/ShotTimerWatch/ShotTimerWatchApp.swift',
    ).readAsStringSync();
    expect(phone, contains('invokeMethod("command"'));
    expect(phone, contains('isProtectedDataAvailable'));
    expect(watch, contains('.handGestureShortcut(.primaryAction)'));
    expect(watch, contains('sendMessage'));
    expect(watch, contains('model.performPrimaryAction()'));
    expect(watch, contains('.disabled(!model.canPerformPrimaryAction)'));
    expect(
        watch,
        contains(
            'tr(model.primaryAction == "stop" ? "watch.stop" : "watch.start")'));
    expect(
      watch,
      contains('model.primaryAction == "stop" ? Color.red : Color.white'),
    );
    expect(
      watch,
      contains('model.primaryAction == "stop" ? Color.white : Color.black'),
    );
    expect(watch, contains('ProgressView().controlSize(.small)'));
    expect(watch, contains('watch.stale'));
    expect(watch, isNot(contains('if !model.resultLines.isEmpty')));
    expect(watch, contains('if model.resultsAreStale'));
    expect(watch, contains('ForEach(model.resultLines, id: \\.self)'));
    expect(watch, isNot(contains('model.metric(')));
    expect(watch, contains('if model.showRetry'));
    expect(watch, contains('Button(tr("watch.retry"))'));
    expect(watch, isNot(contains('Button("Refresh")')));
    expect(
      watch,
      isNot(contains('Watch click = accepted, not the start beep.')),
    );
    for (final obsolete in ['"Again"', '"Done"', '"Cancel"', '.green']) {
      expect(watch, isNot(contains(obsolete)));
    }
    expect(watch, isNot(contains('transferUserInfo')));
  });
  // These are Swift source contracts, not an execution of the native model.
  final source =
      File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
  String section(String from, String to) {
    final start = source.indexOf(from);
    return source.substring(start, source.indexOf(to, start));
  }

  test('native gate rejects expired and replayed IDs before recording them',
      () {
    final gate = File('ios/Shared/WatchLogic.swift').readAsStringSync();
    expect(gate, contains('sent.isFinite'));
    expect(gate, contains('now - sent >= -2, now - sent <= 5'));
    expect(gate,
        contains('guard seen[id] == nil else { return "watch.duplicate" }'));
    expect(gate.indexOf('seen[id] = now'),
        greaterThan(gate.indexOf('watch.duplicate')));
  });
  test(
      'recovery requests only a sync; late replies and timeouts must match the pending ID',
      () {
    final send = section('func send(_ action:', 'func session(');
    for (final path in [
      section('replyHandler: { reply in', 'errorHandler: { _ in'),
      section('errorHandler: { _ in', 'DispatchQueue.main.asyncAfter'),
      section('DispatchQueue.main.asyncAfter', 'func session(')
    ]) {
      expect(path, contains('guard self.pending == id else { return }'));
      expect(path.indexOf('self.pending = nil'),
          greaterThan(path.indexOf('guard self.pending')));
    }
    expect(send, contains('self.invalidateFreshness()'));
    expect(send, contains('self.error = "watch.noReply"'));
    final reconnect =
        section('func sessionReachabilityDidChange', 'var resultsAreStale');
    expect(reconnect, contains('self.invalidateFreshness()'));
    expect(RegExp(r'send\(([^)]*)\)').allMatches(reconnect).map((m) => m[1]),
        ['"sync"']);
  });
  test(
      'wrist wake requires fresh observations but preserves run history for the tip',
      () {
    final reset =
        section('private func invalidateFreshness()', 'private var received');
    expect(
        reset, contains('validAfter = connectingSince.timeIntervalSince1970'));
    expect(reset, isNot(contains('observedRunning =')));
    final apply = section('private func apply(', 'func send(_ action:');
    expect(apply, contains('sent > latestSent, sent >= validAfter'));
    expect(apply, contains('observed >= validAfter'));
    expect(apply, contains('phase == "preparing" && pendingAction == "stop"'));
    expect(
        apply,
        contains(
            'completedObservedRun = completedObservedRun || observedRunning'));
    expect(
        apply,
        contains(
            'completedObservedRun && phase == "finished" && canStart && !tipDismissed && !tipOffered'));
    expect(
        source,
        contains(
            'tipOffered && !tipDismissed && phase == "finished" && canStart'));
  });
}
