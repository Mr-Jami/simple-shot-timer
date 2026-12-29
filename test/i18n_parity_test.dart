// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';

/// A key missing from a locale file renders as the raw key at runtime (see
/// `AppLocalizations.t`), so every shipped locale must carry exactly the keys
/// `en.json` has, with the same `{placeholders}`.
void main() {
  Map<String, Object?> load(String code) =>
      jsonDecode(File('assets/i18n/$code.json').readAsStringSync())
          as Map<String, Object?>;

  final placeholder = RegExp(r'\{(\w+)\}');
  Set<String?> placeholders(Object? value) =>
      placeholder.allMatches(value as String).map((m) => m.group(1)).toSet();

  test('every supported locale has exactly the keys of en.json', () {
    final en = load('en');
    for (final locale in kSupportedAppLocales) {
      final strings = load(locale.code);
      expect(
        strings.keys.toSet(),
        en.keys.toSet(),
        reason: '${locale.code}.json key set differs from en.json',
      );
      for (final entry in strings.entries) {
        expect(
          entry.value,
          isA<String>(),
          reason: '${locale.code}.json: ${entry.key} is not a string',
        );
      }
    }
  });

  test('a button that deletes or drops something never reads as Cancel', () {
    // Issue #126: "Удалить эту серию?" was answered with Отмена or Отменить,
    // two words for "cancel", and the second one deleted the string.
    String start(String text, int length) =>
        text.toLowerCase().substring(0, length);
    for (final locale in kSupportedAppLocales) {
      final strings = load(locale.code).cast<String, String>();
      for (final (key, button) in const [
        ('editor.deleteString', 'common.delete'),
        ('editor.deleteTitle', 'common.delete'),
        ('common.discardChanges', 'common.discard'),
      ]) {
        expect(
            strings[key]!.toLowerCase(), contains(start(strings[button]!, 3)),
            reason: '${locale.code}.json: $key and its button $button '
                'use different words');
      }
      final cancel = start(strings['common.cancel']!, 5);
      for (final key in [
        'common.delete',
        'common.discard',
        'autoConfig.dismiss',
        'editor.leaveUnsaved',
      ]) {
        expect(strings[key]!.toLowerCase(), isNot(startsWith(cancel)),
            reason: '${locale.code}.json: $key reads as Cancel');
      }
    }
  });

  test('a language writes each unit in one way', () {
    // Issue #132. The sentences carry their unit themselves ("Par {duration}s")
    // and the code takes the one of a bare value from `unit.*`.
    const keys = [
      'unit.seconds',
      'unit.milliseconds',
      'unit.hertz',
      'unit.kilohertz',
    ];
    Map<String, String> unitsOf(String code) => {
          for (final key in keys) key: load(code)[key]! as String,
        };
    String bare(String unit) => unit.replaceFirst('{value}', '').trim();
    final everywhere = {
      for (final l in kSupportedAppLocales) ...unitsOf(l.code).values.map(bare),
    };
    // After a number, a placeholder or the dash that stands for no number.
    final used = RegExp(
      '[0-9}\u2014] ?(${everywhere.join('|')})(?!\\p{L})',
      unicode: true,
    );
    for (final locale in kSupportedAppLocales) {
      final units = unitsOf(locale.code);
      for (final unit in units.values) {
        // The sliders put it after the value (see units.dart).
        expect(unit, startsWith('{value}'), reason: locale.code);
      }
      final own = units.values.map(bare).toSet();
      var found = 0;
      load(locale.code).cast<String, String>().forEach((key, text) {
        for (final match in used.allMatches(text)) {
          found++;
          expect(own, contains(match[1]),
              reason: '${locale.code}.json: $key has the unit of another '
                  'language');
        }
      });
      expect(found, greaterThan(20), reason: locale.code);
    }
  });

  test('Russian and Polish counts are right for every number', () {
    // Issue #132: "3 выстрелов". After 2 to 4 both need another form of the noun
    // than after 5, and a translation has one. The noun comes first then:
    // "выстрелов: 3".
    const right = {
      // Shortened, the same for every number.
      'ru home.lastString',
      // Only ever a multiple of 50, and 20.
      'ru settings.historyStringsValue',
      'pl settings.historyStringsValue',
      'ru playlists.full',
      'pl playlists.full',
    };
    final counted = RegExp(r'\{count\} \p{L}', unicode: true);
    expect(
      {
        for (final code in ['ru', 'pl'])
          for (final MapEntry(:key, :value)
              in load(code).cast<String, String>().entries)
            if (counted.hasMatch(value)) '$code $key',
      },
      right,
    );
  });

  final plist = File('ios/Runner/Info.plist').readAsStringSync();
  final iosLocalizations = RegExp(r'<string>([^<]+)</string>')
      .allMatches(
        RegExp(
              r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>',
              dotAll: true,
            ).firstMatch(plist)?.group(1) ??
            '',
      )
      .map((m) => m.group(1)!)
      .toList();

  test('ios/Runner/Info.plist declares every supported locale', () {
    // iOS takes the app's languages from this list and from the <lang>.lproj
    // folders. The next tests check that every language here has its folder.
    expect(iosLocalizations.map((l) => l.split('-').first).toSet(),
        kSupportedAppLocales.map((l) => l.code).toSet());
  });

  test('every iOS localization ships an InfoPlist.strings', () {
    // The App Store lists the languages of the <lang>.lproj folders in the
    // bundle, not CFBundleLocalizations or the Flutter assets: a language
    // without its folder is missing from the App Store page.
    // The microphone, and saving an exported video to Photos (gal). The
    // photo library and camera keys are never asked for (the photo picker
    // needs no permission), but App Store Connect rejects a build whose
    // plugins reference them (image_picker) without them.
    const keys = [
      'NSCameraUsageDescription',
      'NSMicrophoneUsageDescription',
      'NSPhotoLibraryAddUsageDescription',
      'NSPhotoLibraryUsageDescription',
    ];
    String? text(String source, RegExp pattern) =>
        pattern.firstMatch(source)?.group(1);
    for (final key in keys) {
      final stringsEntry =
          RegExp('"$key"\\s*=\\s*"((?:[^"\\\\]|\\\\.)*)";');
      for (final lang in iosLocalizations) {
        final path = '$lang.lproj/InfoPlist.strings';
        final file = File('ios/Runner/$path');
        expect(file.existsSync(), isTrue, reason: 'missing ios/Runner/$path');
        expect(text(file.readAsStringSync(), stringsEntry), isNotEmpty,
            reason: '$path has no $key');
      }
      expect(
        text(File('ios/Runner/en.lproj/InfoPlist.strings').readAsStringSync(),
            stringsEntry),
        text(plist, RegExp('<key>$key</key>\\s*<string>([^<]*)</string>')),
        reason: 'en.lproj overrides Info.plist and must say the same ($key)',
      );
    }
  });

  test('the Runner target bundles the InfoPlist.strings of every language', () {
    // Only an Xcode build would notice a file missing from the build, and CI
    // builds iOS only on release. The app would then ship without that
    // .lproj folder and the App Store page would lose the language.
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final group = RegExp(
      r'(\w{24}) /\* InfoPlist\.strings \*/ = \{\s*isa = PBXVariantGroup;'
      r'\s*children = \(([^)]*)\)',
    ).firstMatch(project);
    expect(group, isNotNull,
        reason: 'project.pbxproj has no InfoPlist.strings variant group');
    String? langOf(String fileRef) => RegExp(
          '$fileRef /\\*[^*]*\\*/ = \\{isa = PBXFileReference;'
          '[^}]*path = "?([^";]+)\\.lproj/InfoPlist\\.strings"?;',
        ).firstMatch(project)?.group(1);
    expect(
      [
        for (final m in RegExp(r'\w{24}').allMatches(group!.group(2)!))
          langOf(m[0]!),
      ],
      unorderedEquals(iosLocalizations),
      reason: 'the InfoPlist.strings variant group must have one '
          '<lang>.lproj/InfoPlist.strings per CFBundleLocalizations entry',
    );

    final runnerPhases = RegExp(
          r'/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?'
          r'buildPhases = \(([^)]*)\)',
          dotAll: true,
        ).firstMatch(project)?.group(1) ??
        '';
    final resourcesPhase =
        RegExp(r'(\w{24}) /\* Resources \*/').firstMatch(runnerPhases)?[1];
    final resources = RegExp(
          '$resourcesPhase /\\* Resources \\*/ = \\{[^}]*?files = \\(([^)]*)\\)',
        ).firstMatch(project)?.group(1) ??
        '';
    final buildFiles = RegExp(
      '(\\w{24}) /\\*[^*]*\\*/ = \\{isa = PBXBuildFile; fileRef = ${group[1]} ',
    ).allMatches(project).map((m) => m[1]!);
    expect(buildFiles.any(resources.contains), isTrue,
        reason: 'InfoPlist.strings is not in Copy Bundle Resources of the '
            'Runner target');
  });

  test('every translation keeps the placeholders of the en string', () {
    final en = load('en');
    for (final locale in kSupportedAppLocales) {
      final strings = load(locale.code);
      for (final entry in en.entries) {
        expect(
          placeholders(strings[entry.key]),
          placeholders(entry.value),
          reason: '${locale.code}.json: ${entry.key} placeholders differ',
        );
      }
    }
  });
}
