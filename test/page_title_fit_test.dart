// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/fitted_title.dart';
import 'package:simple_shot_timer/widgets/tab_header.dart';

import 'roboto.dart';

/// Issue #132: "Сохранённые уп…". The title of a page can be read to its end
/// in every language, on a 360 dp phone. Measured in Roboto, like
/// nav_label_fit_test.
void main() {
  setUpAll(loadRoboto);

  final languages = {
    for (final l in kSupportedAppLocales)
      l.code: (jsonDecode(File('assets/i18n/${l.code}.json').readAsStringSync())
              as Map<String, Object?>)
          .cast<String, String>(),
  };

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    double textScale = 1,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(
        Brightness.light,
        highContrast: false,
        platform: platform,
      ),
      home: home,
    ));
  }

  /// How many lines [title] is painted on.
  int linesOf(WidgetTester tester, String title) => {
        for (final box in tester
            .renderObject<RenderParagraph>(find.text(title))
            .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: title.length)))
          box.top.round(),
      }.length;

  /// Checks that all of [title] is painted in the room it has, and returns
  /// the size of its letters on the screen.
  double expectWhole(WidgetTester tester, String title, String what) {
    final text = tester.renderObject<RenderParagraph>(find.text(title));
    expect(text.didExceedMaxLines, isFalse, reason: '$what is cut off');
    // Two lines are two words, not one broken in the middle.
    expect(linesOf(tester, title), lessThanOrEqualTo(title.split(' ').length),
        reason: '$what breaks inside a word');
    final shown = tester.getRect(find.text(title));
    // The bar is 56 high, 44 on an iPhone; a tab's heading is as high as its
    // title.
    final bar = find.byType(AppBar);
    final room = bar.evaluate().isEmpty
        ? tester.getRect(find.byType(TabHeader))
        : tester.getRect(bar);
    final actions = [
      for (final type in [IconButton, TextButton])
        for (final e in find.byType(type).evaluate())
          if (tester.getRect(find.byWidget(e.widget)).left > 100)
            tester.getRect(find.byWidget(e.widget)).left,
    ];
    final right = actions.fold(room.right, math.min);
    expect(shown.left, greaterThanOrEqualTo(room.left), reason: what);
    expect(shown.right, lessThanOrEqualTo(right + 0.01), reason: what);
    expect(shown.top, greaterThanOrEqualTo(room.top - 0.01), reason: what);
    expect(shown.bottom, lessThanOrEqualTo(room.bottom + 0.01), reason: what);
    expect(tester.takeException(), isNull, reason: what);
    return text.textScaler.scale(text.text.style!.fontSize!) *
        shown.width /
        text.size.width;
  }

  Widget tab(String title, {int actions = 0}) => Scaffold(
        body: TabHeader(title: title, actions: [
          for (var i = 0; i < actions; i++)
            IconButton(icon: const Icon(Icons.add), onPressed: () {}),
        ]),
      );

  /// A page with [save] in its bar, as the drill editor has.
  Widget page(String title, {String? save}) => Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          title: FittedTitle(title),
          actions: [
            if (save != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: TextButton(onPressed: () {}, child: Text(save)),
              ),
          ],
        ),
      );

  const tabs = [
    ('drills.manageTitle', 2),
    ('playlists.title', 2),
    ('video.title', 0),
    ('history.title', 1),
    ('settings.title', 0),
  ];

  testWidgets('the title of a tab is whole, and as large as its neighbours',
      (tester) async {
    for (final MapEntry(key: code, value: strings) in languages.entries) {
      for (final (key, actions) in tabs) {
        final title = strings[key]!;
        await pump(tester, tab(title, actions: actions));
        // A longer translation still fits, but in letters that look out of
        // place next to the other tabs, which have 28.
        expect(expectWhole(tester, title, '$code: "$title"'),
            greaterThanOrEqualTo(25),
            reason: '$code: "$title" needs a shorter translation');
      }
    }
  });

  testWidgets('the title of a page is whole and large enough to read',
      (tester) async {
    for (final MapEntry(key: code, value: strings) in languages.entries) {
      for (final (key, withSave) in const [
        ('drills.new', true),
        ('drills.editTitle', true),
        ('playlists.notes', true),
        ('review.title', false),
        ('settings.section.shotDetection', false),
        ('autoConfig.title', false),
        ('micTest.title', false),
      ]) {
        final title = strings[key]!;
        await pump(tester,
            page(title, save: withSave ? strings['common.save'] : null));
        expect(expectWhole(tester, title, '$code: "$title"'),
            greaterThanOrEqualTo(FittedTitle.smallestLine),
            reason: '$code: "$title"');
        expect(linesOf(tester, title), 1, reason: '$code: "$title"');
      }
    }
  });

  testWidgets('large text cuts no title off and makes none too small',
      (tester) async {
    for (final scale in [1.3, 2.0]) {
      for (final MapEntry(key: code, value: strings) in languages.entries) {
        for (final (key, actions) in tabs) {
          final title = strings[key]!;
          await pump(tester, tab(title, actions: actions), textScale: scale);
          // Never smaller than at the normal text size.
          expect(expectWhole(tester, title, '$code x$scale: "$title"'),
              greaterThanOrEqualTo(24),
              reason: '$code x$scale: "$title"');
          expect(linesOf(tester, title), 1, reason: '$code x$scale: "$title"');
        }
        final title = strings['drills.editTitle']!;
        await pump(tester, page(title, save: strings['common.save']),
            textScale: scale);
        // On one line this one had 10 in Russian at 200 %.
        expect(expectWhole(tester, title, '$code x$scale: "$title"'),
            greaterThanOrEqualTo(FittedTitle.smallestLine),
            reason: '$code x$scale: "$title"');
        if (code == 'ru') {
          expect(linesOf(tester, title), 2, reason: '$code x$scale: "$title"');
        }
      }
    }
  });

  testWidgets('the centred titles of an iPhone are whole too', (tester) async {
    for (final scale in [1.0, 2.0]) {
      for (final MapEntry(key: code, value: strings) in languages.entries) {
        for (final key in ['drills.new', 'drills.editTitle']) {
          final title = strings[key]!;
          await pump(tester, page(title, save: strings['common.save']),
              textScale: scale, platform: TargetPlatform.iOS);
          expect(expectWhole(tester, title, '$code x$scale: "$title"'),
              greaterThanOrEqualTo(FittedTitle.smallestLine),
              reason: '$code x$scale: "$title"');
        }
      }
    }
    // Centred, where there is the room.
    await pump(tester, page('Notes'), platform: TargetPlatform.iOS);
    expect(tester.getCenter(find.text('Notes')).dx, closeTo(180, 1));
  });

  testWidgets('a title that has the room keeps its size and its place',
      (tester) async {
    await pump(tester, tab('History', actions: 1));
    expect(expectWhole(tester, 'History', 'the tab'), closeTo(28, 0.01));
    expect(tester.getTopLeft(find.text('History')).dx, 16);
    await pump(tester, page('Review'));
    expect(expectWhole(tester, 'Review', 'the page'), closeTo(22, 0.01));
  });

  test('every page names itself with a title that fits', () {
    // A playlist's page has a name someone typed, and cuts it off.
    final plain = RegExp(r'AppBar\(\s*title: (const )?Text\(([^\r\n]*)');
    final found = [
      for (final f
          in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart'))
          for (final m in plain.allMatches(f.readAsStringSync())) m[2],
    ];
    expect(found, ['playlist.name),'], reason: 'use FittedTitle');
  });
}
