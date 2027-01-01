// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final watch =
      File('ios/ShotTimerWatch/ShotTimerWatchApp.swift').readAsStringSync();
  test('every watch label and command error has text in all eight languages',
      () {
    final sources = [
      watch,
      for (final path in [
        'ios/Shared/WatchLogic.swift',
        'ios/Runner/WatchBridge.swift',
        'lib/services/watch_remote.dart'
      ])
        File(path).readAsStringSync()
    ].join(' ');
    final keys = RegExp(r'\bwatch\.[a-zA-Z]+')
        .allMatches(sources)
        .map((m) => m[0]!)
        .toSet();
    expect(
        keys,
        containsAll([
          'watch.start',
          'watch.help',
          'watch.tip',
          'watch.noReply',
          'watch.shots'
        ]));
    for (final lang in ['en', 'de', 'es', 'fi', 'fr', 'pl', 'pt', 'ru']) {
      final strings =
          jsonDecode(File('assets/i18n/$lang.json').readAsStringSync()) as Map;
      expect(strings.keys.where((k) => k.startsWith('watch.')),
          unorderedEquals(keys),
          reason: lang);
      for (final key in {
        ...keys,
        'mic.refused',
        'errors.startFailed',
        'errors.micStartFailed',
        'errors.saveFailed'
      }) {
        expect((strings[key] as String).trim(), isNotEmpty,
            reason: '$lang $key');
      }
    }
  });
  test('mic instructions distinguish first use from denial in every locale',
      () {
    for (final lang in ['en', 'de', 'es', 'fi', 'fr', 'pl', 'pt', 'ru']) {
      final strings =
          jsonDecode(File('assets/i18n/$lang.json').readAsStringSync()) as Map;
      expect(strings['watch.micFirst'], contains(strings['home.start']),
          reason: lang);
      expect(strings['watch.micDenied'], contains('Shot Timer'), reason: lang);
      expect(strings['watch.micDenied'], isNot(strings['watch.micFirst']));
    }
  });
  test('only a fresh foreground Timer snapshot can show mic instructions', () {
    final phone = File('ios/Runner/WatchBridge.swift').readAsStringSync();
    expect(phone, contains('recordPermission == .granted'));
    expect(phone, isNot(contains('requestRecordPermission')));
    expect(phone, contains('if screenReady && phoneActive'));
    expect(phone,
        contains('case .undetermined: value["micHint"] = "watch.micFirst"'));
    expect(
        phone, contains('case .denied: value["micHint"] = "watch.micDenied"'));
    expect(phone, contains('value["ready"] = screenReady && foreground'));
    final status = watch.substring(
        watch.indexOf('var status: String'), watch.indexOf('var canStop:'));
    expect(
        status, contains('return state["micHint"] as? String ?? "watch.open"'));
    expect(status.indexOf('return "watch.connection"'),
        inInclusiveRange(0, status.indexOf('state["micHint"]')));
    expect(watch, contains('"watch.micFirst", "watch.micDenied"'));
  });
  test('watch can load help and errors offline, with English fallback', () {
    expect(watch, contains('Locale.preferredLanguages'));
    expect(watch, contains('subdirectory: "i18n"'));
    expect(watch, contains('load("en")'));
    expect(watch, contains('Text(tr(model.status))'));
    expect(watch, contains('Text(tr(model.error))'));
  });
  test('only Got it dismisses the tip; Learn how opens gesture help', () {
    final tip = watch.substring(watch.indexOf('if model.showDoubleTapTip'),
        watch.indexOf('Label(tr("watch.help")'));
    expect(tip,
        contains('Button(tr("watch.gotIt")) { model.dismissDoubleTapTip() }'));
    final learn = tip.substring(tip.indexOf('Button(tr("watch.learn"))'));
    expect(learn, contains('helpAtDoubleTap = true'));
    expect(learn, contains('model.helpPresented = true'));
    expect(learn, isNot(contains('dismissDoubleTapTip()')));
    expect(tip, isNot(contains('model.send(')));
  });

  test('watch actions are distinct from each other and from cancel/discard',
      () {
    for (final code in ['en', 'de', 'es', 'fi', 'fr', 'pl', 'pt', 'ru']) {
      final strings =
          jsonDecode(File('assets/i18n/$code.json').readAsStringSync()) as Map;
      String label(String key) => (strings[key] as String).trim().toLowerCase();
      final used = {label('common.cancel'), label('common.discard')};
      for (final key in ['start', 'stop', 'gotIt', 'learn', 'help', 'retry']) {
        expect(used.add(label('watch.$key')), isTrue,
            reason: '$code: ambiguous watch.$key');
      }
    }
  });
}
