// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final project = File(
    'ios/Runner.xcodeproj/project.pbxproj',
  ).readAsStringSync();

  test('Runner and the watch compile their own sources and shared logic', () {
    final runner = _target(project, 'Runner');
    final watch = _target(project, 'ShotTimerWatch');
    final runnerSources = _entry(project, _reference(runner, 'Sources'));
    final watchSources = _entry(project, _reference(watch, 'Sources'));
    expect(runnerSources, contains('WatchBridge.swift in Sources'));
    expect(watchSources, contains('ShotTimerWatchApp.swift in Sources'));
    expect(runnerSources, contains('WatchLogic.swift in Sources'));
    expect(watchSources, contains('WatchLogic.swift in Sources'));
  });

  test('Runner depends on and embeds the watch application', () {
    final runner = _target(project, 'Runner');
    final watch = _target(project, 'ShotTimerWatch');
    final embed = _entry(project, _reference(runner, 'Embed Watch Content'));
    final dependency = _entry(
      project,
      _reference(runner, 'PBXTargetDependency'),
    );
    final product = _reference(watch, 'ShotTimerWatch.app');
    final embeddedProduct = _entry(
      project,
      _reference(embed, 'ShotTimerWatch.app in Embed Watch Content'),
    );
    expect(
      dependency,
      contains('target = ${_targetId(project, 'ShotTimerWatch')}'),
    );
    expect(embed, contains('dstSubfolderSpec = 16;'));
    expect(embeddedProduct, contains('fileRef = $product'));
  });

  final watchConfigs = _entry(
    project,
    _reference(_target(project, 'ShotTimerWatch'),
        'Build configuration list for PBXNativeTarget "ShotTimerWatch"'),
  );
  for (final mode in ['Debug', 'Profile', 'Release']) {
    test('watch $mode uses Flutter versions and watchOS build settings', () {
      final config = _entry(project, _reference(watchConfigs, mode));
      expect(config, contains(r'MARKETING_VERSION = "$(FLUTTER_BUILD_NAME)";'));
      expect(config,
          contains(r'CURRENT_PROJECT_VERSION = "$(FLUTTER_BUILD_NUMBER)";'));
      expect(config, contains('GENERATE_INFOPLIST_FILE = YES;'));
      final base = RegExp(r'baseConfigurationReference = ([0-9A-F]{24})')
          .firstMatch(config);
      expect(base, isNotNull);
      expect(_entry(project, base!.group(1)!),
          contains('path = Flutter/Generated.xcconfig;'));
      expect(config, contains('SDKROOT = watchos;'));
      expect(
          config, contains('SUPPORTED_PLATFORMS = "watchos watchsimulator";'));
      expect(config, contains(r'ARCHS = "$(ARCHS_STANDARD)";'));
      expect(
          config,
          contains(
              r'CONFIGURATION_BUILD_DIR = "$(BUILD_DIR)/$(CONFIGURATION)$(EFFECTIVE_PLATFORM_NAME)";'));
    });
  }

  test('watch resources point to the shared translation folder', () {
    final watch = _target(project, 'ShotTimerWatch');
    final resources = _entry(project, _reference(watch, 'Resources'));
    final build = _entry(project, _reference(resources, 'i18n in Resources'));
    final folder = _entry(project, _reference(build, 'i18n'));
    expect(folder, contains('lastKnownFileType = folder;'));
    expect(folder, contains('path = ../assets/i18n;'));
    expect(folder, contains('sourceTree = SOURCE_ROOT;'));
  });

  test('the watch target includes its launcher icon source asset', () {
    final watch = _target(project, 'ShotTimerWatch');
    final resources = _entry(project, _reference(watch, 'Resources'));
    expect(resources, contains('Assets.xcassets in Resources'));
    final catalog = Directory(
      'ios/ShotTimerWatch/Assets.xcassets/AppIcon.appiconset',
    );
    final manifest =
        jsonDecode(File('${catalog.path}/Contents.json').readAsStringSync())
            as Map<String, dynamic>;
    final images = (manifest['images'] as List).cast<Map<String, dynamic>>();
    final icon = images.singleWhere((image) => image['platform'] == 'watchos');
    expect(icon['size'], '1024x1024');
    final bytes = File('${catalog.path}/${icon['filename']}').readAsBytesSync();
    expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(bytes.skip(16).take(8), [0, 0, 4, 0, 0, 0, 4, 0]);
  });
}

String _target(String project, String name) =>
    _entry(project, _targetId(project, name));

String _targetId(String project, String name) => RegExp(
      r'^\s*([0-9A-F]{24}) /\* ' +
          RegExp.escape(name) +
          r' \*/ = \{\s*isa = PBXNativeTarget;',
      multiLine: true,
    ).firstMatch(project)!.group(1)!;

String _reference(String source, String name) => RegExp(
      r'([0-9A-F]{24}) /\* ' + RegExp.escape(name) + r' \*/',
    ).firstMatch(source)!.group(1)!;

String _entry(String project, String id) => RegExp(
      r'^\t\t' + id + r' /\* [^\n]+ \*/ = (\{[^\n]*?\};|\{\n[\s\S]*?^\t\t\};)',
      multiLine: true,
    ).firstMatch(project)!.group(1)!;
