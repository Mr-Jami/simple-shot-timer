// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/drill_link.dart';

void main() {
  test('the Runner target compiles every Swift file in ios/Runner', () {
    // The project lists its files one by one. A Swift file left out builds
    // fine until something calls it, and CI builds iOS only on deploys: the
    // video channels would be missing at run time.
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final runnerPhases = RegExp(
          r'/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?'
          r'buildPhases = \(([^)]*)\)',
          dotAll: true,
        ).firstMatch(project)?.group(1) ??
        '';
    final sourcesPhase =
        RegExp(r'(\w{24}) /\* Sources \*/').firstMatch(runnerPhases)?[1];
    expect(sourcesPhase, isNotNull, reason: 'Runner has no Sources phase');
    final sources = RegExp(
          '$sourcesPhase /\\* Sources \\*/ = \\{[^}]*?files = \\(([^)]*)\\)',
        ).firstMatch(project)?.group(1) ??
        '';
    final compiled = {
      for (final m in RegExp(r'(\w{24}) /\*').allMatches(sources))
        RegExp(
          '${m[1]} /\\*[^*]*\\*/ = \\{isa = PBXBuildFile; '
          'fileRef = \\w{24} /\\* ([^*]+?) \\*/',
        ).firstMatch(project)?[1],
    };

    final swift = [
      for (final f in Directory('ios/Runner').listSync())
        if (f is File && f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ];
    expect(swift, contains('ClipExportChannel.swift'));
    for (final name in swift) {
      expect(compiled, contains(name),
          reason: '$name is not in the Runner target\'s Compile Sources');
    }
  });

  test('the Runner target bundles the layered app icon', () {
    // iOS 26 and later draw the icon from ios/Runner/AppIcon.icon (an Icon
    // Composer document). Xcode only picks it up when the Runner target
    // copies it and its name is the target's app icon name; a miss still
    // builds, with the flat icon of the asset catalog.
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final runnerPhases = RegExp(
          r'/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?'
          r'buildPhases = \(([^)]*)\)',
          dotAll: true,
        ).firstMatch(project)?.group(1) ??
        '';
    final resourcesPhase =
        RegExp(r'(\w{24}) /\* Resources \*/').firstMatch(runnerPhases)?[1];
    expect(resourcesPhase, isNotNull, reason: 'Runner has no Resources phase');
    final resources = RegExp(
          '$resourcesPhase /\\* Resources \\*/ = \\{[^}]*?'
          'files = \\(([^)]*)\\)',
        ).firstMatch(project)?.group(1) ??
        '';
    final copied = {
      for (final m in RegExp(r'(\w{24}) /\*').allMatches(resources))
        RegExp(
          '${m[1]} /\\*[^*]*\\*/ = \\{isa = PBXBuildFile; '
          'fileRef = (\\w{24}) /\\*',
        ).firstMatch(project)?[1],
    };
    final iconRef = RegExp(
      r'(\w{24}) /\* AppIcon\.icon \*/ = \{isa = PBXFileReference; '
      r'lastKnownFileType = folder\.iconcomposer\.icon; '
      r'path = AppIcon\.icon; sourceTree = "<group>"; \};',
    ).firstMatch(project)?[1];
    expect(iconRef, isNotNull,
        reason: 'the project has no file reference for AppIcon.icon');
    expect(copied, contains(iconRef),
        reason: 'AppIcon.icon is not in the Runner target\'s resources');

    final names = {
      for (final m in RegExp(r'ASSETCATALOG_COMPILER_APPICON_NAME = (\w+);')
          .allMatches(project))
        m[1],
    };
    expect(names, {'AppIcon'},
        reason: 'the app icon name has to be the name of the .icon file');

    // Every layer's image is in the package, and nothing else is.
    final icon = Directory('ios/Runner/AppIcon.icon');
    final doc = jsonDecode(File('${icon.path}/icon.json').readAsStringSync())
        as Map<String, dynamic>;
    final used = <String>{};
    for (final group in doc['groups'] as List) {
      for (final layer in (group as Map)['layers'] as List) {
        final name = (layer as Map)['image-name'];
        if (name != null) used.add(name as String);
        for (final s in (layer['image-name-specializations'] ?? []) as List) {
          used.add((s as Map)['value'] as String);
        }
      }
    }
    final onDisk = {
      for (final f in Directory('${icon.path}/Assets').listSync())
        f.uri.pathSegments.last,
    };
    expect(used, isNotEmpty);
    expect(onDisk, used);
  });

  test('the app\'s Swift calls no required-reason API', () {
    // App Store Connect flags these without a reason in a privacy manifest
    // (ITMS-91053). The plugins bring their own manifests; Runner has none,
    // so its code stays clear of Apple's list: file timestamps, system boot
    // time, disk space, active keyboards and user defaults.
    expect(File('ios/Runner/PrivacyInfo.xcprivacy').existsSync(), isFalse,
        reason: 'Runner has a privacy manifest now: check its reasons '
            'instead, and that the target copies it');
    final apis = RegExp(
      r'\b(systemUptime|mach_absolute_time|UserDefaults|NSUserDefaults|'
      r'activeInputModes|attributesOfItem|fileModificationDate|'
      r'contentModificationDateKey|creationDateKey|contentAccessDateKey|'
      r'volumeAvailableCapacity\w*|systemFreeSize|systemSize|getattrlist|'
      r'stat|fstat|lstat|statfs|fstatfs|statvfs|fstatvfs)\b',
    );
    for (final f in Directory('ios/Runner').listSync()) {
      if (f is! File || !f.path.endsWith('.swift')) continue;
      final lines = f.readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        final code = line.split('//').first;
        expect(apis.firstMatch(code)?[0], isNull,
            reason: '${f.uri.pathSegments.last}:${i + 1}');
      }
    }
  });

  test('the pickers know every call the app makes to them', () {
    // Both ends are strings, and no test runs the Swift side: a name that
    // only one of them has is a "Choose video" that does nothing.
    final swift = File('ios/Runner/ClipFilesChannel.swift').readAsStringSync();
    final dart = File('lib/services/video/clip_picker.dart').readAsStringSync();
    expect(swift, contains('case "pickVideo", "pickVideoFromPhotos":'));
    expect(swift, contains('case "cancel":'));
    for (final name in [
      'pickVideo',
      'pickVideoFromPhotos',
      'cancel',
      'copyProgress',
      'pickId',
      'targetDir',
      'fraction',
    ]) {
      expect(swift, contains('"$name"'), reason: 'ClipFilesChannel.swift');
      expect(dart, contains("'$name'"), reason: 'clip_picker.dart');
    }
  });

  test('the app claims its site for links to shared drills, and no more', () {
    // Universal Links (issue #92): iOS opens https://simpleshottimer.com/d
    // in the app when the site names the app (apple-app-site-association,
    // see share_page_test.dart) and the app, signed with this entitlement,
    // names the site. A miss on either side still builds; the link then
    // opens Safari. The provisioning profile has to allow Associated
    // Domains, or signing the App Store build fails.
    final entitlements =
        File('ios/Runner/Runner.entitlements').readAsStringSync();
    final keys = [
      for (final m in RegExp(r'<key>([^<]*)</key>').allMatches(entitlements))
        m[1],
    ];
    expect(keys, ['com.apple.developer.associated-domains']);
    final values = [
      for (final m
          in RegExp(r'<string>([^<]*)</string>').allMatches(entitlements))
        m[1],
    ];
    // Links only, and only the site the app writes into its own links.
    final site = Uri.parse(DrillLink.forCode('X')).host;
    expect(values, ['applinks:$site']);

    // Signed into every configuration of the Runner target, the release
    // that reaches a phone among them.
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final listId = RegExp(
      r'buildConfigurationList = (\w{24}) '
      r'/\* Build configuration list for PBXNativeTarget "Runner" \*/',
    ).firstMatch(project)?[1];
    expect(listId, isNotNull, reason: 'Runner has no configuration list');
    final list = RegExp(
          '$listId /\\*[^*]*\\*/ = \\{\\s*isa = XCConfigurationList;\\s*'
          'buildConfigurations = \\(([^)]*)\\)',
        ).firstMatch(project)?[1] ??
        '';
    final configurations = [
      for (final m in RegExp(r'(\w{24}) /\* (\w+) \*/').allMatches(list))
        (id: m[1]!, name: m[2]!),
    ];
    expect(
      [for (final c in configurations) c.name],
      unorderedEquals(['Debug', 'Release', 'Profile']),
    );
    for (final c in configurations) {
      final settings = RegExp(
        '${c.id} /\\* ${c.name} \\*/ = \\{[^}]*?buildSettings = \\{([^}]*)\\}',
      ).firstMatch(project)?[1];
      expect(settings, isNotNull, reason: c.name);
      expect(
        settings,
        contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'),
        reason: c.name,
      );
    }
  });
}
