// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_code.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_link.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/shared_item.dart';

/// The page a shared drill's link opens in a browser (website/public/d.html,
/// issue #92), and the two files in which the site vouches for the app, to
/// Android and to Apple. The website has no tests of its own and CI runs
/// these, so what the site has in common with the app, and what the page
/// must never do, is pinned here.
void main() {
  final html = File('website/public/d.html').readAsStringSync();
  final script = File('website/public/d.js').readAsStringSync();

  /// The script without its comments, which talk about what it avoids.
  final code = script
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n')
      .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');

  /// The name Android knows the app by.
  final appId = RegExp(r'applicationId = "([^"]+)"')
      .firstMatch(File('android/app/build.gradle.kts').readAsStringSync())![1]!;

  /// The content type the host is told to send for [path], if any.
  String? typeServed(String path) {
    final headers = File('website/public/_headers').readAsLinesSync();
    final rule = headers.indexOf(path);
    if (rule < 0) return null;
    for (final line in headers.skip(rule + 1)) {
      // A rule's headers are the indented lines right below its path.
      if (!line.startsWith(' ')) break;
      final header = line.trim().split(': ');
      if (header.first == 'Content-Type') return header.last;
    }
    return null;
  }

  test('checks a code against the same characters and length as the app', () {
    expect(code, contains('var MAX_LENGTH = ${DrillCode.maxLength};'));
    const pattern = r'/^[A-Za-z0-9._~-]+$/';
    expect(code, contains('$pattern.test(code)'));
    // Every code the app writes passes that check.
    final check = RegExp(pattern.substring(1, pattern.length - 1));
    final par = DrillConfig.fromSettings(const AppSettings(
      drillMode: DrillMode.par,
      delayMode: DelayMode.random,
      parRepeatCount: 4,
    ));
    for (final item in [
      SharedDrill(name: 'Bill Drill', config: par),
      SharedDrill(name: 'Übung für Anfänger 🎯', config: par),
      SharedPlaylist(
        name: 'Morgenrunde',
        autoPlay: false,
        breakSeconds: 120,
        drills: [
          for (var i = 0; i < 20; i++)
            SharedDrill(name: 'Station ${i + 1}', config: par),
        ],
      ),
    ]) {
      final written = DrillCode.encode(item)!;
      expect(check.hasMatch(written), isTrue, reason: written);
      expect(written.length, lessThanOrEqualTo(DrillCode.maxLength));
    }
  });

  test('hands the link to this app, at the address the app answers to', () {
    expect(code, contains("var PACKAGE = '$appId';"));
    final link = DrillLink.forCode('X');
    expect(link, 'https://simpleshottimer.com/d#X');
    expect(code, contains("var APP_LINK = 'simpleshottimer.com/d';"));
    expect(code, contains(';scheme=https;package='));
    // Served at exactly the address of the links, with no redirect.
    expect(
      File('website/public/_redirects').readAsLinesSync(),
      contains(matches(RegExp(r'^/d\s+/d\.html\s+200$'))),
    );
  });

  test('the site vouches for this app, so that Android opens a link in it', () {
    // Android looks for the file at this address on the host of the links.
    final file = File('website/public/.well-known/assetlinks.json');
    final statements = jsonDecode(file.readAsStringSync()) as List<dynamic>;
    expect(statements, hasLength(1));
    final statement = statements.single as Map<String, dynamic>;
    expect(statement.keys, unorderedEquals(['relation', 'target']));
    // Links only: no sharing of saved sign-in data and the like.
    expect(
      statement['relation'],
      ['delegate_permission/common.handle_all_urls'],
    );
    final target = statement['target'] as Map<String, dynamic>;
    expect(
      target.keys,
      unorderedEquals(
        ['namespace', 'package_name', 'sha256_cert_fingerprints'],
      ),
    );
    expect(target['namespace'], 'android_app');
    expect(target['package_name'], appId);
    // The key Google signs the Play releases with: 32 bytes, as Android
    // compares them (capital letters, colons).
    final keys = target['sha256_cert_fingerprints'] as List<dynamic>;
    expect(keys, isNotEmpty);
    for (final key in keys) {
      expect(key, matches(RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){31}$')));
    }
    // Android takes the file only as JSON.
    expect(typeServed('/.well-known/assetlinks.json'), 'application/json');
  });

  test('the site names this app to Apple too, for the same address only', () {
    // What iOS asks Apple for, which fetches it from the host of the links.
    final file = File('website/public/.well-known/apple-app-site-association');
    final all = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    // Links only: no shared passwords, no app clips.
    expect(all.keys, ['applinks']);
    final applinks = all['applinks'] as Map<String, dynamic>;
    expect(applinks.keys, ['details']);
    final details = applinks['details'] as List<dynamic>;
    expect(details, hasLength(1));
    final detail = details.single as Map<String, dynamic>;
    expect(detail.keys, unorderedEquals(['appIDs', 'components']));

    // The app, as Apple knows it: the prefix of its App ID (ten capitals
    // and digits), a dot and the bundle identifier of the Runner target.
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final bundleIds = {
      for (final m in RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+);')
          .allMatches(project))
        // The watch companion does not handle the phone's universal links.
        if (!m[1]!.endsWith('.RunnerTests') && !m[1]!.endsWith('.watchkitapp'))
          m[1]!,
    };
    expect(bundleIds, hasLength(1));
    final apps = detail['appIDs'] as List<dynamic>;
    expect(apps, hasLength(1));
    expect(
      apps.single,
      matches(RegExp('^[A-Z0-9]{10}\\.${RegExp.escape(bundleIds.single)}\$')),
    );

    // The addresses the Android app claims, and no other page of the site.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final claimed = [
      for (final m in RegExp(r'android:path="([^"]+)"').allMatches(manifest))
        m[1]!,
    ];
    expect(claimed, ['/d', '/d/']);
    expect(detail['components'], [
      for (final path in claimed) {'/': path},
    ]);

    // The file has no extension: without the rule it is not served as JSON.
    expect(
      typeServed('/.well-known/apple-app-site-association'),
      'application/json',
    );
  });

  test('shows a stranger\'s text as text, and keeps nothing', () {
    for (final never in [
      'innerHTML',
      'outerHTML',
      'insertAdjacentHTML',
      'document.write',
      'eval(',
      'new Function',
      // Nothing is stored: the website privacy policy says so.
      'localStorage',
      'sessionStorage',
      'document.cookie',
      'indexedDB',
      // Nothing is sent.
      'fetch(',
      'XMLHttpRequest',
      'sendBeacon',
      'WebSocket',
      'new Image',
    ]) {
      expect(code, isNot(contains(never)), reason: never);
    }
    // The page does not read the code: the app has the one decoder.
    expect(code, isNot(contains('atob')));
    expect(code, isNot(contains('.split(')));
  });

  test('has no script of its own in the page and loads nothing from elsewhere',
      () {
    final scripts = RegExp(r'<script\b[^>]*>(.*?)</script>', dotAll: true)
        .allMatches(html)
        .toList();
    expect(scripts, hasLength(1));
    expect(scripts.single[0], '<script src="/d.js" defer></script>');
    // No handler written into a tag either: the site's policy forbids both.
    expect(RegExp(r'\son\w+\s*=').hasMatch(html), isFalse);
    expect(html, isNot(contains('javascript:')));
    for (final source in RegExp(r'(?:src|href)="([^"]*)"').allMatches(html)) {
      final url = source[1]!;
      final store = url.startsWith('https://play.google.com/store/apps/') ||
          url.startsWith('https://apps.apple.com/app/');
      expect(url.startsWith('/') || store, isTrue, reason: url);
      // The links to the stores carry no drill.
      expect(url, isNot(contains('#')));
    }
    expect(html, contains('<meta name="robots" content="noindex">'));
    expect(html, contains('<meta name="referrer" content="no-referrer">'));
  });
}
