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
/// A page may use a widget of Flutter's Material library only when someone
/// has decided how it looks on an iPhone: [_allowed] says which, and why.
/// [_rules] says what to use in place of the others. A Flutter update that
/// brings a new control fails here too, until someone has decided about it.
///
/// If you are here because of a failure: use what the message names. If the
/// app needs a control that has no shared version yet, add one to
/// `lib/widgets/adaptive/` that draws both looks, test it on both platforms
/// in `adaptive_controls_test.dart`, and name it in [_rules]. "Controls" in
/// CONTRIBUTING.md has the steps.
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

/// The Material names a page may use as they are, and why. Anything else of
/// that library is a problem until it is in here or in [_rules].
const _allowed = {
  'the theme gives it its iPhone look': [
    'AppBar',
    'AppBarTheme',
    'FilledButton',
    'IconButton',
    'InkWell',
    'ListTile',
    'OutlinedButton',
    'Slider',
    'TextButton',
  ],
  'it adapts by itself, some with .adaptive, which _rules asks for': [
    'BackButton',
    'BackButtonIcon',
    'Checkbox',
    'CheckboxListTile',
    'CircularProgressIndicator',
    'CloseButton',
    'CloseButtonIcon',
    'MaterialPageRoute',
    'RefreshIndicator',
    'SelectableText',
    'Switch',
    'SwitchListTile',
    'Tooltip',
    'TooltipTheme',
  ],
  'it looks the same on both, as iOS has nothing for it in Flutter': [
    'Card',
    'Chip',
    'ChoiceChip',
    'Divider',
    'Material',
    'ReorderableListView',
    'Scaffold',
    'ScaffoldMessenger',
    'ScaffoldMessengerState',
    'SnackBar',
    'SnackBarAction',
    'showLicensePage',
    'showModalBottomSheet',
  ],
  'nothing of it is seen': [
    'ButtonSegment',
    'ColorScheme',
    'Colors',
    'Icons',
    'MaterialApp',
    'MaterialLocalizations',
    'Theme',
    'ThemeData',
    'VisualDensity',
  ],
};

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

/// iOS controls of Flutter that need no rule of their own, and why. A page
/// uses none of them either.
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
  // What the phone can do, not how the app looks on it.
  ('lib/screens/main_shell.dart', _platformCheck),
  ('lib/screens/mic_flows.dart', _platformCheck),
  ('lib/screens/video_editor_screen.dart', _platformCheck),
  ('lib/widgets/timeline/timeline_controller.dart', _platformCheck),
};

const _platformCheck = 'a platform check';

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

RegExp _mention(String banned) => banned == _platformCheck
    ? RegExp(r'\b(Platform\.is\w+|defaultTargetPlatform|TargetPlatform'
        r'|appleLook|drawsAppleControls)\b')
    : banned.endsWith('(')
        ? RegExp('\\b${banned.substring(0, banned.length - 1)}'
            r'(<[^()]*>)?(\(|\.new\b)')
        : RegExp('\\b${RegExp.escape(banned)}\\b');

/// Every public class of Flutter's Material library, and its functions that
/// show something.
final Set<String> _material = {
  for (final f in _dartFiles(_flutter('material')))
    for (final m in RegExp(
      r'^(?:(?:abstract|base|final|sealed|interface|mixin) )*class ([A-Z]\w+)'
      r'|^[A-Z]\w*[^\n(]* (show[A-Z]\w+)[<(]'
      r'|^void (show[A-Z]\w+)[<(]',
      multiLine: true,
    ).allMatches(f.readAsStringSync()))
      (m[1] ?? m[2] ?? m[3])!,
};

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
  // What no rule names. Each word once: a page is long.
  final words = {
    for (final m in RegExp(r'\b[A-Za-z]\w+\b').allMatches(code)) m[0]!,
  };
  final decided = {
    for (final names in _allowed.values) ...names,
    for (final rule in _rules.values)
      for (final banned in rule.banned) banned.split(RegExp(r'[(.]')).first,
  };
  for (final word in words) {
    if (_material.contains(word) && !decided.contains(word)) {
      check(word, _mention(word),
          'nothing before someone has decided how it looks on an iPhone');
    }
    if (RegExp(r'^Cupertino[A-Z]').hasMatch(word) &&
        !_rules.containsKey(word)) {
      check(word, _mention(word),
          'the Material one, or a shared control in $_folder');
    }
  }
  check(_platformCheck, _mention(_platformCheck),
      'a shared control in $_folder, or the theme');
  check('a theme for one page', RegExp(r'\bTheme\('), 'lib/theme/');
  check(
    'a colour or an effect of its own',
    RegExp(r'\b((in)?active(Thumb|Track)?Color|splashFactory|splashColor)\s*:'),
    'the one of the theme',
  );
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
    expect(_material, containsAll(['Switch', 'Drawer', 'showDatePicker']));
    bool draws(String path) =>
        path.startsWith('lib/screens/') || path.startsWith('lib/widgets/');
    final pages = [
      for (final f in _dartFiles(Directory('lib')))
        if (draws(_path(f)) && !_path(f).startsWith(_folder)) f,
    ];
    expect(pages, isNotEmpty);
    final problems = [
      for (final f in pages) ..._problems(_path(f), _codeOf(f)),
    ];
    expect(problems, isEmpty,
        reason: 'These would look like Android on an iPhone, or the other way '
            'round. See "Controls" in CONTRIBUTING.md.');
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
      'final make = Checkbox.new;',
      // No rule names these.
      'FloatingActionButton(onPressed: f)',
      'ElevatedButton(onPressed: f, child: c)',
      'drawer: Drawer(child: c)',
      'CupertinoButton(onPressed: f, child: c)',
      'MaterialBanner(content: c)',
      'Navigator.push(c, CupertinoPageRoute(builder: b))',
      'color: CupertinoColors.systemRed',
      // A look made by the page itself.
      'EdgeInsets.all(Platform.isIOS ? 20 : 16)',
      'if (defaultTargetPlatform == TargetPlatform.iOS) x()',
      'if (context.appleLook) x()',
      'Theme(data: d, child: c)',
      'SliderTheme(data: d, child: c)',
      'Switch.adaptive(value: v, activeColor: Colors.green)',
      'InkWell(splashFactory: f)',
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
      'Theme.of(context).colorScheme',
      'FilledButton.icon(onPressed: f)',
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

  test('an exception is for the one place it was made for', () {
    for (final (path, banned) in _exceptions) {
      final places = _codeOf(File(path))
          .split('\n')
          .where((line) => _mention(banned).hasMatch(line));
      // The timeline keeps the platform it is told and asks it in one place.
      final expected = path.endsWith('timeline_controller.dart') ? 2 : 1;
      expect(places, hasLength(expected), reason: '$path: $banned');
    }
  });

  test('every control in $_folder has both looks', () {
    // The sheet is for the controls next to it, which ask before they show it.
    const forApple = '${_folder}apple_action_sheet.dart';
    final files = _dartFiles(Directory(_folder)).toList();
    expect(files, hasLength(greaterThan(5)));
    final tested = File('test/adaptive_controls_test.dart').readAsStringSync();
    for (final f in files) {
      if (_path(f) == forApple) continue;
      expect(tested, contains(_path(f).replaceFirst('lib/', '')),
          reason: '${_path(f)} has no test for its two looks');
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
        r'\w*(?:Widget|Scrollbar|FormField)\b',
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
      final adaptive = RegExp(
          r'^\s+(?:const |factory )*([A-Z]\w+)\.adaptive\(\s*\{',
          multiLine: true);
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
