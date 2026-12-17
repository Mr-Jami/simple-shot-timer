// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';

void main() {
  AppLocalizations strings(Map<String, String> map) =>
      AppLocalizations(const Locale('en'), map);

  test('fills each placeholder, and leaves what it has no value for', () {
    final l = strings({'a': 'Par {duration}s x {count}', 'b': 'Plain'});
    expect(l.t('a', args: {'duration': '2.0', 'count': 4}), 'Par 2.0s x 4');
    expect(l.t('a', args: {'duration': '2.0'}), 'Par 2.0s x {count}');
    expect(l.t('a'), 'Par {duration}s x {count}');
    expect(l.t('b', args: {'count': 1}), 'Plain');
    expect(l.t('a', args: {'duration': null, 'count': 4}), 'Par s x 4');
    expect(l.t('missing.key'), 'missing.key');
  });

  // A drill name from a shared link is a stranger's text (issue #92). It
  // goes into sentences with other placeholders, and must come out of them
  // as it went in.
  test('a value that reads like a placeholder is not filled a second time', () {
    final l = strings({
      'renamed': 'You have “{name}”. Saved as “{newName}”.',
      'position': 'Drill {current} of {total} · {name}',
    });
    expect(
      l.t('renamed', args: {'name': '{newName}', 'newName': 'Bill (2)'}),
      'You have “{newName}”. Saved as “Bill (2)”.',
    );
    expect(
      l.t('renamed', args: {'newName': 'Bill (2)', 'name': '{newName}'}),
      'You have “{newName}”. Saved as “Bill (2)”.',
    );
    expect(
      l.t('position',
          args: {'name': '{total} {current}', 'current': 1, 'total': 9}),
      'Drill 1 of 9 · {total} {current}',
    );
  });

  test('the real strings a shared name goes into keep it as it is', () {
    final en = (jsonDecode(File('assets/i18n/en.json').readAsStringSync())
            as Map<String, dynamic>)
        .cast<String, String>();
    final l = strings(en);
    const name = '{newName} {name} {count} {sensitivity}';
    expect(
      l.t('import.renamedDrill', args: {'name': name, 'newName': '$name (2)'}),
      'You already have a different drill called “$name”. '
      'This one will be saved as “$name (2)”.',
    );
    expect(
      l.t('import.savedDrill', args: {'name': name}),
      'Added “$name” to your drills',
    );
    expect(
      l.t('playlists.position', args: {'current': 2, 'total': 5, 'name': name}),
      'Drill 2 of 5 · $name',
    );
  });
}
