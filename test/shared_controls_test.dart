// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Issue #124: on iPhone the app draws iOS controls, on Android Material
/// ones. That holds for as long as every page takes its controls from
/// `lib/widgets/adaptive/` or uses one the theme adapts. These tests fail
/// when one does not, and say what to use instead.
///
/// The table is keyed by the iOS controls Flutter has. A Flutter update that
/// brings a new one fails here too, until someone has decided about it.
///
/// If you are here because of a failure: use what the message names. If the
/// app needs a control that has no shared version yet, add one to
/// `lib/widgets/adaptive/` that draws both looks, test it on both platforms
/// in `adaptive_controls_test.dart`, and name it in the table.
const _folder = 'lib/widgets/adaptive/';

class _Rule {
  const _Rule(this.use, this.banned);

  /// What a page uses instead.
  final String use;

  /// The names that may only be written in [_folder]. `X(` means the plain
  /// constructor alone: `X.adaptive(` is fine.
  final List<String> banned;
}

const _dialog = 'AppDialog with showAppDialog, or confirmDialog';
const _noneYet = 'nothing yet: add a shared control for it to $_folder';

/// Flutter's iOS controls, and what the app has for each.
const _rules = {
  'CupertinoActivityIndicator': _Rule(
    'CircularProgressIndicator.adaptive',
    ['CircularProgressIndicator('],
  ),
  'CupertinoLinearActivityIndicator': _Rule(
    'AppProgressBar',
    ['LinearProgressIndicator'],
  ),
  'CupertinoTabBar': _Rule(
    'AppNavigationBar',
    ['NavigationBar', 'BottomNavigationBar', 'NavigationRail', 'TabBar'],
  ),
  'CupertinoCheckbox': _Rule(
    'Checkbox.adaptive or CheckboxListTile.adaptive',
    ['Checkbox(', 'CheckboxListTile('],
  ),
  'CupertinoContextMenu': _Rule(_noneYet, []),
  'CupertinoDatePicker': _Rule(_noneYet, [
    'showDatePicker',
    'showDateRangePicker',
    'DatePickerDialog',
    'CalendarDatePicker',
    'InputDatePickerFormField',
  ]),
  'CupertinoTimerPicker': _Rule(
    _noneYet,
    ['showTimePicker', 'TimePickerDialog'],
  ),
  'CupertinoAlertDialog': _Rule(_dialog, [
    'AlertDialog',
    'SimpleDialog',
    'Dialog',
    'AboutDialog',
    'showDialog',
    'showAdaptiveDialog',
    'showGeneralDialog',
    'showAboutDialog',
  ]),
  'CupertinoActionSheet': _Rule('AppMenuButton', [
    'PopupMenuButton',
    'PopupMenuItem',
    'CheckedPopupMenuItem',
    'showMenu',
    'MenuAnchor',
    'MenuBar',
    'MenuItemButton',
    'SubmenuButton',
  ]),
  'CupertinoExpansionTile': _Rule(
    _noneYet,
    ['ExpansionTile', 'ExpansionPanelList'],
  ),
  'CupertinoPicker': _Rule('AppPickerTile, or EnumChoice for a few', [
    'DropdownButton',
    'DropdownButtonFormField',
    'DropdownMenu',
    'DropdownMenuItem',
    'ListWheelScrollView',
  ]),
  'CupertinoRadio': _Rule(
    'EnumChoice, AppSegments or AppPickerTile',
    ['Radio', 'RadioListTile'],
  ),
  'CupertinoSliverRefreshControl': _Rule(
    'RefreshIndicator.adaptive',
    ['RefreshIndicator('],
  ),
  'CupertinoSearchTextField': _Rule(_noneYet, ['SearchBar', 'SearchAnchor']),
  'CupertinoSlidingSegmentedControl': _Rule(
    'AppSegments',
    ['SegmentedButton', 'ToggleButtons'],
  ),
  // The theme gives Slider its iOS look. The unfilled part of Flutter's own
  // iOS slider is too faint, and no colour can be set for it.
  'CupertinoSlider': _Rule('Slider, plain', ['Slider.adaptive', 'RangeSlider']),
  'CupertinoSwitch': _Rule(
    'SwitchListTile.adaptive or Switch.adaptive',
    ['Switch(', 'SwitchListTile('],
  ),
  'CupertinoTextField': _Rule(
    'AppTextField',
    ['TextField', 'TextFormField', 'InputDecoration', 'Autocomplete'],
  ),
};

/// iOS controls of Flutter that need no rule, and why.
const _settled = {
  'the theme gives the Material one its iOS look': [
    'CupertinoButton',
    'CupertinoNavigationBar',
    'CupertinoSliverNavigationBar',
    'CupertinoNavigationBarBackButton',
  ],
  'the Material one adapts by itself': [
    'CupertinoAdaptiveTextSelectionToolbar',
    'CupertinoDesktopTextSelectionToolbar',
    'CupertinoDesktopTextSelectionToolbarButton',
    'CupertinoTextSelectionToolbar',
    'CupertinoTextSelectionToolbarButton',
    'CupertinoSpellCheckSuggestionsToolbar',
    'CupertinoTextMagnifier',
    'CupertinoMagnifier',
    'CupertinoScrollbar',
    'CupertinoPageTransition',
    'CupertinoFullscreenDialogTransition',
  ],
  'the rows and pages of the app look the same on both': [
    'CupertinoListTile',
    'CupertinoListTileChevron',
    'CupertinoListSection',
    'CupertinoFormRow',
    'CupertinoFormSection',
    'CupertinoTextFormFieldRow',
    'CupertinoPageScaffold',
    'CupertinoTabScaffold',
    'CupertinoTabView',
    'CupertinoSheetTransition',
  ],
  'a part of another one': [
    'CupertinoActionSheetAction',
    'CupertinoDialogAction',
    'CupertinoContextMenuAction',
    'CupertinoPickerDefaultSelectionOverlay',
    'CupertinoPopupSurface',
    'CupertinoFocusHalo',
    'CupertinoUserInterfaceLevel',
    'CupertinoPageScaffoldBackgroundColor',
  ],
  'an older version of another one': ['CupertinoSegmentedControl'],
  'not a control': ['CupertinoApp', 'CupertinoTheme'],
};

/// Where a page has a banned control after all, and why.
const _exceptions = {
  // The ring of an export with its share in the middle. The iOS spinner
  // has no ring; a download on an iPhone shows one too.
  ('lib/screens/video_export_dialog.dart', 'CircularProgressIndicator('),
  // Its colours, for AppSegments.
  ('lib/theme/app_theme.dart', 'SegmentedButton'),
  // A picture of the buttons that Reels and TikTok draw over a video.
  ('lib/widgets/video/clear_area_hint.dart', 'Icons.more_horiz'),
};

/// The source of [file] with comments and the text of strings taken out, so
/// that a control may be written about. The lines stay the lines.
String _codeOf(File file) {
  final noise = RegExp(
    r'//[^\n]*'
    r'|/\*[\s\S]*?\*/'
    r"|r?'''[\s\S]*?'''"
    r'|r?"""[\s\S]*?"""'
    r"|r'[^'\n]*'"
    r'|r"[^"\n]*"'
    r"|'(?:\\.|[^'\\\n])*'"
    r'|"(?:\\.|[^"\\\n])*"',
  );
  return file.readAsStringSync().replaceAllMapped(
        noise,
        (m) => '\n' * '\n'.allMatches(m[0]!).length,
      );
}

RegExp _mention(String banned) => banned.endsWith('(')
    ? RegExp('\\b${banned.substring(0, banned.length - 1)}'
        r'(<[^()]*>)?\(')
    : RegExp('\\b${RegExp.escape(banned)}\\b');

/// What is wrong in [code], as `line: what, and what to use`.
List<String> _problems(String path, String code) {
  final lines = code.split('\n');
  final problems = <String>[];
  void check(String what, RegExp pattern, String use) {
    if (_exceptions.contains((path, what))) return;
    for (final (i, line) in lines.indexed) {
      if (pattern.hasMatch(line)) {
        problems.add('$path:${i + 1}: $what -> use $use');
      }
    }
  }

  for (final MapEntry(key: cupertino, value: rule) in _rules.entries) {
    check(cupertino, _mention(cupertino), rule.use);
    for (final banned in rule.banned) {
      check(banned, _mention(banned), rule.use);
    }
  }
  check('an iOS dialog or sheet', RegExp(r'\bshowCupertino\w+'),
      '$_dialog, AppMenuButton or AppPickerTile');
  check('an iOS icon', RegExp(r'\bCupertinoIcons\b'), 'Icons');
  for (final name in _adaptiveIcons) {
    // "share" is also share_outlined, share_rounded and share_sharp.
    final variants = RegExp('\\bIcons\\.(ios_)?$name'
        r'(_ios|_ios_new|_android)?(_outlined|_rounded|_sharp)?\b');
    check('Icons.$name', variants,
        name == 'arrow_back' ? 'BackButtonIcon()' : 'Icons.adaptive.$name');
  }
  return problems;
}

/// The icons that differ by platform, as `Icons.adaptive` has them.
/// `more` is more_vert and more_horiz.
const _adaptiveIcons = [
  'arrow_back',
  'arrow_forward',
  'flip_camera',
  'more_vert',
  'more_horiz',
  'share',
];

/// The sources of the Flutter that runs this test.
Directory _flutter(String library) {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final root = (config['packages']! as List)
      .cast<Map<String, Object?>>()
      .singleWhere((p) => p['name'] == 'flutter')['rootUri']! as String;
  return Directory.fromUri(Uri.parse('$root/lib/src/$library'));
}

Iterable<File> _dartFiles(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _path(File f) => f.path.replaceAll(r'\', '/');

void main() {
  test('every page takes its controls from $_folder or from the theme', () {
    final files = _dartFiles(Directory('lib')).toList();
    expect(files, isNotEmpty);
    final problems = [
      for (final f in files)
        if (!_path(f).startsWith(_folder)) ..._problems(_path(f), _codeOf(f)),
    ];
    expect(problems, isEmpty,
        reason: 'These controls look like Android on an iPhone, or the other '
            'way round. See "Controls" in CONTRIBUTING.md.');
  });

  test('the check finds what it is for', () {
    List<String> find(String code) => _problems('lib/x.dart', code);

    for (final code in [
      'showDialog<bool>(context: context, builder: b)',
      'builder: (ctx) => AlertDialog(title: t)',
      'const m.AlertDialog.adaptive()',
      'SwitchListTile(value: v)',
      'trailing: PopupMenuButton<_Action>(',
      'CircularProgressIndicator()',
      'DropdownButton<String?>(',
      'Radio<int>(value: 1)',
      'Checkbox(value: v)',
      'const Icon(Icons.share)',
      'const Icon(Icons.ios_share_outlined)',
      'Icon(Icons.more_vert)',
      'Icon(Icons.arrow_back_ios_new)',
      'CupertinoSwitch(value: v)',
      'showCupertinoModalPopup<int>(',
      'showDatePicker(context: c)',
    ]) {
      expect(find(code), isNotEmpty, reason: code);
    }
    for (final code in [
      'SwitchListTile.adaptive(value: v)',
      'const CircularProgressIndicator.adaptive(strokeWidth: 2)',
      'Icon(Icons.adaptive.share_outlined)',
      'AppTextField(controller: c)',
      'AppDialog(title: t)',
      'Slider(value: v)',
      'AppNavigationBar(selectedIndex: 0)',
      'const BackButtonIcon()',
      'child: ShotTimeDialog()',
    ]) {
      expect(find(code), isEmpty, reason: code);
    }
    // The line is the one in the file.
    expect(find('a\n\nAlertDialog()').single, startsWith('lib/x.dart:3: '));
  });

  test('comments and texts may name a control', () {
    final file = File('${Directory.systemTemp.createTempSync().path}/x.dart')
      ..writeAsStringSync(r'''
/// Like an AlertDialog.
/* A TextField
   and more */
final a = 'not a PopupMenuButton, it\'s "text"'; // showDialog(
final b = "Switch('x')"; final c = TextField();
''');
    addTearDown(() => file.parent.deleteSync(recursive: true));
    expect(
        _problems('x', _codeOf(file)), ['x:5: TextField -> use AppTextField']);
  });

  test('no exception is left over', () {
    for (final (path, banned) in _exceptions) {
      expect(_codeOf(File(path)), contains(_mention(banned)),
          reason: '$path no longer has $banned: take it off the list');
    }
  });

  test('every control in $_folder has both looks', () {
    // The sheet is for the controls next to it, which ask before they show it.
    const forApple = 'apple_action_sheet.dart';
    final files = _dartFiles(Directory(_folder)).toList();
    expect(files, hasLength(greaterThan(5)));
    for (final f in files) {
      if (_path(f).endsWith(forApple)) continue;
      final code = _codeOf(f);
      expect(code, contains('appleLook'), reason: _path(f));
      expect(code, contains(RegExp(r'\bCupertino\w+|showAppleActionSheet')),
          reason: _path(f));
    }
    final users = [
      for (final f in _dartFiles(Directory('lib')))
        if (_codeOf(f).contains('showAppleActionSheet')) _path(f),
    ];
    expect(users, everyElement(startsWith(_folder)));
  });

  test('every shared control the rules name exists and is documented', () {
    final own = [for (final f in _dartFiles(Directory('lib'))) _codeOf(f)];
    final named = {
      for (final rule in _rules.values)
        ...RegExp(r'\b(App[A-Z]\w+|showApp\w+|confirmDialog|EnumChoice)\b')
            .allMatches(rule.use)
            .map((m) => m[0]!),
    };
    expect(named, contains('AppDialog'));
    // The table people and agents read before they write a page.
    final guide = File('CONTRIBUTING.md').readAsStringSync();
    for (final name in named) {
      expect(guide, contains('`$name`'), reason: 'CONTRIBUTING.md, Controls');
      expect(
        own.any((code) => RegExp('(class |> |bool> )$name\\b').hasMatch(code)),
        isTrue,
        reason: name,
      );
    }
  });

  group('A Flutter update brought something new:', () {
    test('an iOS control nobody has decided about', () {
      final widget = RegExp(
        r'^class (Cupertino\w+)(?:<[^{]*>)?\s+extends '
        r'(?:StatelessWidget|StatefulWidget|InheritedWidget|RawScrollbar|FormField)',
        multiLine: true,
      );
      final all = {
        for (final f in _dartFiles(_flutter('cupertino')))
          for (final m in widget.allMatches(f.readAsStringSync())) m[1]!,
      };
      expect(all, contains('CupertinoSwitch'));
      final decided = {
        ..._rules.keys,
        for (final names in _settled.values) ...names,
      };
      expect(all.difference(decided), isEmpty,
          reason: 'Give each a rule in _rules, or a reason in _settled.');
      expect(decided.difference(all), isEmpty,
          reason: 'Flutter no longer has these.');
    });

    test('a Material control with an .adaptive version', () {
      final adaptive = RegExp(r'\b([A-Z]\w+)\.adaptive\(\{');
      final all = {
        for (final f in _dartFiles(_flutter('material')))
          for (final m in adaptive.allMatches(f.readAsStringSync())) m[1]!,
      };
      expect(all, contains('Switch'));
      final decided = {
        for (final rule in _rules.values)
          for (final banned in rule.banned)
            banned.replaceAll('(', '').replaceAll('.adaptive', ''),
      };
      expect(all.difference(decided), isEmpty,
          reason: 'Ban the plain one in _rules.');
    });

    test('an icon that differs by platform', () {
      final icons =
          File('${_flutter('material').path}/icons.dart').readAsStringSync();
      final body = icons.substring(
        icons.indexOf('class PlatformAdaptiveIcons'),
        icons.indexOf('class Icons'),
      );
      final all = {
        for (final m in RegExp(r'IconData get (\w+)').allMatches(body))
          m[1]!.replaceFirst(RegExp(r'_(outlined|rounded|sharp)$'), ''),
      };
      expect(all, isNotEmpty);
      expect(
        all.difference({..._adaptiveIcons, 'more'}),
        isEmpty,
        reason: 'Add it to _adaptiveIcons.',
      );
    });
  });
}
