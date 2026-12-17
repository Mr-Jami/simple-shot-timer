// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/services/background_service.dart';

const _res = 'android/app/src/main/res';

/// An XML file's text without its comments, so that a line commented out
/// does not count.
String _xml(String path) => File(path)
    .readAsStringSync()
    .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

/// The files a resource reference such as `@drawable/name` resolves to, over
/// every qualifier (`drawable`, `drawable-v24`, ...). A colour is a value,
/// not a file: for `@color/name` these are the values files that define it.
List<File> _resolve(String reference) {
  final match = RegExp(r'^@(\w+)/(\w+)$').firstMatch(reference);
  if (match == null) return const [];
  final type = match[1]!;
  final name = match[2]!;
  final found = <File>[];
  for (final dir in Directory(_res).listSync().whereType<Directory>()) {
    final folder = dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    final qualifiedType = folder.split('-').first;
    for (final file in dir.listSync().whereType<File>()) {
      final fileName = file.uri.pathSegments.last;
      if (qualifiedType == type &&
          RegExp('^$name\\.(xml|png|webp)\$').hasMatch(fileName)) {
        found.add(file);
      } else if (type == 'color' &&
          qualifiedType == 'values' &&
          fileName.endsWith('.xml') &&
          _xml(file.path).contains('<color name="$name">')) {
        found.add(file);
      }
    }
  }
  return found;
}

/// The value of [attribute] on the manifest's `<application>` element.
String? _applicationAttribute(String attribute) {
  final application = RegExp(r'<application\b[^>]*>')
      .firstMatch(_xml('android/app/src/main/AndroidManifest.xml'))?[0];
  if (application == null) fail('no <application> in the manifest');
  return RegExp('android:$attribute="([^"]*)"').firstMatch(application)?[1];
}

void main() {
  group('launcher icon', () {
    // Android 8 and later take mipmap-anydpi-v26/<icon>.xml, an adaptive
    // icon the launcher cuts to its own shape; older versions take the PNGs.
    // A layer that points at nothing fails the build, but a missing
    // monochrome layer or a missing adaptive file builds fine and only shows
    // on a phone: no themed icon, or the flat PNG where an adaptive icon
    // belongs.
    String iconName() => _applicationAttribute('icon')!.split('/').last;
    File adaptiveFile() => File('$_res/mipmap-anydpi-v26/${iconName()}.xml');

    Map<String, String> layers() => {
          for (final m in RegExp(
            r'<(background|foreground|monochrome)\b[^>]*'
            r'android:drawable="([^"]*)"',
          ).allMatches(_xml(adaptiveFile().path)))
            m[1]!: m[2]!,
        };

    test('the manifest names a mipmap, and it has an adaptive version', () {
      expect(_applicationAttribute('icon'), matches(r'^@mipmap/\w+$'));
      final file = adaptiveFile();
      expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
      expect(_xml(file.path), contains('<adaptive-icon'));
    });

    test('a round icon, if the manifest names one, is adaptive too', () {
      // Launchers with round icons take android:roundIcon over android:icon.
      final round = _applicationAttribute('roundIcon');
      if (round == null) return;
      expect(round, matches(r'^@mipmap/\w+$'));
      final file = File('$_res/mipmap-anydpi-v26/${round.split('/').last}.xml');
      expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
    });

    test('background, foreground and monochrome layers all exist', () {
      final found = layers();
      for (final layer in ['background', 'foreground', 'monochrome']) {
        expect(found, contains(layer),
            reason: 'the adaptive icon has no <$layer> with a drawable');
        expect(_resolve(found[layer]!), isNotEmpty,
            reason: '<$layer> points at ${found[layer]}, which does not '
                'exist in $_res');
      }
    });

    test('the monochrome layer is one opaque colour', () {
      // A themed icon keeps only the layer's alpha and tints it. Shapes in
      // several colours would merge into one blob, and a half-transparent
      // one would come out faded. The layer shares its drawable with the
      // foreground, so colouring the foreground would break it unnoticed.
      final files = _resolve(layers()['monochrome'] ?? '');
      expect(files, isNotEmpty);
      for (final file in files) {
        final xml = _xml(file.path);
        expect(xml, contains('<vector'), reason: file.path);
        final fills = {
          for (final m
              in RegExp(r'android:fillColor="([^"]*)"').allMatches(xml))
            m[1]!.toUpperCase(),
        };
        expect(fills, hasLength(1),
            reason: '${file.path} fills its paths with $fills');
        expect(fills.single, matches(r'^#(FF)?[0-9A-F]{6}$'),
            reason: 'not an opaque colour');
        for (final other in [
          'fillAlpha',
          'strokeColor',
          'alpha',
          '<gradient',
        ]) {
          expect(xml, isNot(contains(other)), reason: file.path);
        }
      }
    });

    test('the PNGs for Android 7 are still there', () {
      // minSdk is 24 (Flutter's default), below the adaptive icon's 26.
      for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        final png = File('$_res/mipmap-$density/${iconName()}.png');
        expect(png.existsSync(), isTrue, reason: '${png.path} is missing');
      }
    });
  });

  group('run notification icon', () {
    // The foreground service plugin takes the launcher icon as the
    // notification's small icon unless it is given another. From Android 8
    // that is the adaptive icon, which crashes the System UI of Android 8.0
    // when it stands in a notification (issuetracker.google.com/68716460).
    // A name the manifest does not have gives the plugin icon 0, and a
    // notification without an icon stops the app when a run starts.
    test('the manifest has the icon BackgroundService asks for', () {
      final manifest = _xml('android/app/src/main/AndroidManifest.xml');
      final resource = RegExp(
        '<meta-data\\s+android:name="'
        '${RegExp.escape(BackgroundService.notificationIconMetaData)}"\\s+'
        'android:resource="([^"]*)"',
      ).firstMatch(manifest)?[1];
      expect(resource, isNotNull,
          reason: 'no <meta-data> named '
              '${BackgroundService.notificationIconMetaData} with a resource');
      expect(resource, startsWith('@drawable/'));

      final files = _resolve(resource!);
      expect(files, isNotEmpty, reason: '$resource does not exist in $_res');
      for (final file in files) {
        expect(_xml(file.path), contains('<vector'),
            reason: '${file.path} must be a plain shape, not an adaptive '
                'icon or a picture with a background');
      }
    });

    test('the service is started with that icon', () {
      final source =
          File('lib/services/background_service.dart').readAsStringSync();
      final start =
          RegExp(r'FlutterForegroundTask\.startService\((.*?)\);', dotAll: true)
              .firstMatch(source)?[1];
      expect(start, isNotNull, reason: 'startService call not found');
      expect(
        start!.replaceAll(RegExp(r'\s+'), ''),
        contains('notificationIcon:constNotificationIcon('
            'metaDataName:notificationIconMetaData)'),
      );
    });
  });

  // Shared drills arrive as https://simpleshottimer.com/d#<code> (issue
  // #92). CI compiles no Android code, so what the manifest must say for
  // that to be safe is pinned here.
  group('drill links', () {
    const manifestPath = 'android/app/src/main/AndroidManifest.xml';

    /// The `<intent-filter>` elements of the manifest's one activity.
    List<String> filters() => [
          for (final match in RegExp(
            r'<intent-filter\b.*?</intent-filter>',
            dotAll: true,
          ).allMatches(_xml(manifestPath)))
            match[0]!,
        ];

    /// The values [attribute] has on the `<data>` elements of [filter].
    Set<String> data(String filter, String attribute) => {
          for (final tag in RegExp(r'<data\b[^>]*>').allMatches(filter))
            for (final match in RegExp('android:$attribute="([^"]*)"')
                .allMatches(tag[0]!))
              match[1]!,
        };

    test('the app opens the page of shared drills and no other address', () {
      final links = [
        for (final f in filters())
          if (f.contains('android.intent.action.VIEW')) f,
      ];
      expect(links, hasLength(1), reason: 'one filter takes links');
      final filter = links.single;
      expect(filter, contains('android:autoVerify="true"'));
      expect(filter, contains('android.intent.category.DEFAULT'));
      expect(filter, contains('android.intent.category.BROWSABLE'));
      // https only, the app's own site only, and of that only /d. Anything
      // wider (a prefix, a pattern, no path at all) would take pages that
      // belong in the browser, the privacy policy among them.
      expect(data(filter, 'scheme'), {'https'});
      expect(data(filter, 'host'), {'simpleshottimer.com'});
      expect(data(filter, 'path'), {'/d', '/d/'});
      for (final wider in [
        'pathPrefix',
        'pathPattern',
        'pathAdvancedPattern',
        'pathSuffix',
        'mimeType',
        'port',
      ]) {
        expect(data(filter, wider), isEmpty, reason: wider);
      }
      // No scheme of the app's own: any other app could claim it too.
      expect(_xml(manifestPath), isNot(contains('android:scheme="simpleshottimer"')));
    });

    test('the privacy link in Settings is not a link the app opens itself',
        () {
      final legal = File('lib/utils/legal.dart').readAsStringSync();
      final urls = RegExp(r"'(https://simpleshottimer\.com[^']*)'")
          .allMatches(legal)
          .map((m) => Uri.parse(m[1]!))
          .toList();
      expect(urls, isNotEmpty);
      for (final url in urls) {
        expect(url.path, isNot(anyOf('/d', '/d/')), reason: '$url');
      }
    });

    test('a link opens the one running app, never a second copy of it', () {
      final activity = RegExp(r'<activity\b[^>]*>')
          .firstMatch(_xml(manifestPath))?[0];
      expect(activity, isNotNull);
      // singleTop would start a second MainActivity, with its own timer
      // and its own stale list of drills, inside the task of the app the
      // link was tapped in.
      expect(activity, contains('android:launchMode="singleTask"'));
      expect(
        RegExp(r'<activity\b').allMatches(_xml(manifestPath)),
        hasLength(1),
      );
    });

    test('the app still asks for no internet access', () {
      final manifest = _xml(manifestPath);
      final asked = {
        for (final tag in RegExp(r'<uses-permission\b[^>]*>').allMatches(manifest))
          if (!tag[0]!.contains('tools:node="remove"'))
            RegExp(r'android:name="([^"]*)"').firstMatch(tag[0]!)![1]!,
      };
      // Exactly these, as before links. A new one here means a new line in
      // the privacy policy and in the store listings first.
      expect(asked, {
        'android.permission.RECORD_AUDIO',
        'android.permission.WAKE_LOCK',
        'android.permission.VIBRATE',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_MICROPHONE',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.WRITE_EXTERNAL_STORAGE',
      });
    });

    test('a link is shown once: the activity drops it when it is rebuilt', () {
      final source = File(
        'android/app/src/main/kotlin/cc/jami/simpleshottimer/MainActivity.kt',
      ).readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      final onCreate = RegExp(
        r'override fun onCreate\(savedInstanceState: Bundle\?\) \{(.*?)\n    \}',
        dotAll: true,
      ).firstMatch(source)?[1];
      expect(onCreate, isNotNull, reason: 'MainActivity.onCreate not found');
      final body = onCreate!.replaceAll(RegExp(r'\s+'), '');
      // Rebuilt from a saved state or from Recents: the link in the intent
      // was shown the first time round.
      expect(body, contains('savedInstanceState!=null'));
      expect(body, contains('Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY'));
      // Before Flutter reads the intent, which super.onCreate sets off.
      final cleared = body.indexOf('intent.data=null');
      final superCall = body.indexOf('super.onCreate(savedInstanceState)');
      expect(cleared, greaterThanOrEqualTo(0));
      expect(superCall, greaterThan(cleared));
    });
  });
}
