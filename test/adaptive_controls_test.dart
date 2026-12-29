// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/utils/slider_units.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_dialog.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_menu_button.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_navigation_bar.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_picker_tile.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_progress_bar.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_segments.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_slider.dart';
import 'package:simple_shot_timer/widgets/adaptive/app_text_field.dart';
import 'package:simple_shot_timer/widgets/confirm_dialog.dart';
import 'package:simple_shot_timer/widgets/settings_slider.dart';

const _android = TargetPlatform.android;
const _iPhone = TargetPlatform.iOS;
const _platforms = [_android, _iPhone];

/// WCAG contrast ratio: 1 for two equal colours, 21 for black and white.
double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Issue #124: each shared control has the look of the platform and does the
/// same on both. That the pages use them is what shared_controls_test checks.
void main() {
  // rootBundle caches each loaded string as a future that belongs to the
  // test that loaded it; a later test awaiting it never resumes.
  setUp(rootBundle.clear);

  /// Shows [body] with the look of [platform] and returns the theme.
  Future<ThemeData> pump(
    WidgetTester tester,
    TargetPlatform platform,
    WidgetBuilder body, {
    Brightness brightness = Brightness.light,
    bool highContrast = false,
  }) async {
    final theme = buildAppTheme(
      brightness,
      highContrast: highContrast,
      platform: platform,
    );
    // A tree of its own each time: nothing is carried over or animated from
    // the look shown before.
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: theme,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: Center(child: Builder(builder: body))),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.byType(Scaffold).evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(find.byType(Scaffold), findsOneWidget);
    return theme;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The colour [text] is drawn in.
  Color? colorOf(WidgetTester tester, String text) => tester
      .widget<RichText>(find.descendant(
        of: find.text(text),
        matching: find.byType(RichText),
      ))
      .text
      .style
      ?.color;

  group('AppDialog', () {
    /// Opens a dialog with [actions]; the function says what it was closed
    /// with, and 'open' while it is not.
    Future<Object? Function()> open(
      WidgetTester tester,
      TargetPlatform platform,
      List<AppDialogAction> Function(BuildContext) actions, {
      bool dismissible = true,
    }) async {
      Object? result = 'open';
      await pump(
        tester,
        platform,
        (context) => TextButton(
          onPressed: () async => result = await showAppDialog<Object>(
            context: context,
            dismissible: dismissible,
            builder: (ctx) => AppDialog(
              title: 'Title',
              content: const Text('Body'),
              actions: actions(ctx),
            ),
          ),
          child: const Text('open'),
        ),
      );
      await tap(tester, find.text('open'));
      return () => result;
    }

    List<AppDialogAction> three(BuildContext ctx) => [
          AppDialogAction(
            label: 'Cancel',
            role: AppDialogRole.cancel,
            onPressed: () => Navigator.pop(ctx),
          ),
          AppDialogAction(
            label: 'Other',
            onPressed: () => Navigator.pop(ctx, 'other'),
          ),
          AppDialogAction(
            label: 'Delete',
            role: AppDialogRole.destructive,
            onPressed: () => Navigator.pop(ctx, 'delete'),
          ),
        ];

    testWidgets('is a Material dialog on Android', (tester) async {
      final result = await open(tester, _android, three);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Other'), findsOneWidget);
      final delete = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Delete'));
      final scheme = Theme.of(tester.element(find.text('Title'))).colorScheme;
      expect(delete.style!.backgroundColor!.resolve({}), scheme.error);
      await tap(tester, find.text('Other'));
      expect(result(), 'other');
    });

    testWidgets('is an iOS alert on iPhone, with Cancel at the end',
        (tester) async {
      final result = await open(tester, _iPhone, three);
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      for (final material in [AlertDialog, FilledButton]) {
        expect(find.byType(material), findsNothing);
      }
      final [cancel, other, delete] = [
        for (final label in ['Cancel', 'Other', 'Delete'])
          tester.getCenter(find.text(label)).dy,
      ];
      expect(other, lessThan(delete));
      expect(delete, lessThan(cancel));
      final scheme = Theme.of(tester.element(find.text('Title'))).colorScheme;
      expect(colorOf(tester, 'Delete'), scheme.error);
      expect(colorOf(tester, 'Other'), scheme.primary);
      await tap(tester, find.text('Delete'));
      expect(result(), 'delete');
    });

    testWidgets('has two buttons side by side on iPhone, Cancel on the left',
        (tester) async {
      await open(
        tester,
        _iPhone,
        (ctx) => [three(ctx).first, three(ctx).last],
      );
      final cancel = tester.getCenter(find.text('Cancel'));
      final delete = tester.getCenter(find.text('Delete'));
      expect(cancel.dy, delete.dy);
      expect(cancel.dx, lessThan(delete.dx));
    });

    testWidgets('closes with a tap outside on Android only', (tester) async {
      for (final (platform, dismissible, closes) in [
        (_android, true, true),
        (_android, false, false),
        (_iPhone, true, false),
      ]) {
        final result =
            await open(tester, platform, three, dismissible: dismissible);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(result(), closes ? isNull : 'open',
            reason: '$platform, dismissible: $dismissible');
      }
    });

    testWidgets('a button without an action does nothing', (tester) async {
      for (final platform in _platforms) {
        final result = await open(
          tester,
          platform,
          (ctx) => [
            three(ctx).first,
            const AppDialogAction(
              label: 'Save',
              role: AppDialogRole.confirm,
              onPressed: null,
            ),
          ],
        );
        await tap(tester, find.text('Save'));
        expect(result(), 'open', reason: '$platform');
        await tap(tester, find.text('Cancel'));
        expect(result(), isNull, reason: '$platform');
      }
    });

    testWidgets('a button shows that its work is done, on both',
        (tester) async {
      for (final platform in _platforms) {
        for (final done in [false, true]) {
          await open(
            tester,
            platform,
            (ctx) => [
              AppDialogAction(
                label: 'Copy',
                icon: Icons.copy,
                done: done,
                onPressed: () {},
              ),
              three(ctx).first,
            ],
          );
          expect(find.text('Copy'), findsOneWidget);
          expect(
            find.byIcon(Icons.check),
            done ? findsOneWidget : findsNothing,
            reason: '$platform',
          );
        }
      }
    });

    testWidgets('a button can say where it is', (tester) async {
      for (final platform in _platforms) {
        Rect? where;
        await open(
          tester,
          platform,
          (ctx) => [
            AppDialogAction.at(
              label: 'Share',
              icon: Icons.adaptive.share_outlined,
              onPressedAt: (rect) => where = rect,
            ),
            three(ctx).first,
          ],
        );
        await tap(tester, find.text('Share'));
        expect(where, isNotNull, reason: '$platform');
        expect(where!.contains(tester.getCenter(find.text('Share'))), isTrue,
            reason: '$platform');
        expect(where!.width, lessThan(400), reason: '$platform');
      }
    });

    testWidgets('confirmDialog answers the same on both', (tester) async {
      for (final platform in _platforms) {
        for (final (button, answer) in [('Cancel', false), ('Yes', true)]) {
          bool? result;
          await pump(
            tester,
            platform,
            (context) => TextButton(
              onPressed: () async => result = await confirmDialog(
                context,
                title: 'Sure?',
                confirmLabel: 'Yes',
              ),
              child: const Text('ask'),
            ),
          );
          await tap(tester, find.text('ask'));
          await tap(tester, find.text(button));
          expect(result, answer, reason: '$platform $button');
        }
      }
    });
  });

  group('AppMenuButton', () {
    const items = [
      AppMenuItem(value: 'edit', label: 'Edit'),
      AppMenuItem(value: 'export', label: 'Export', enabled: false),
      AppMenuItem(value: 'delete', label: 'Delete', destructive: true),
    ];

    testWidgets('opens a menu on Android and a sheet on iPhone',
        (tester) async {
      for (final platform in _platforms) {
        final picked = <String>[];
        final theme = await pump(
          tester,
          platform,
          (_) => AppMenuButton<String>(
            sheetTitle: 'Bill Drill',
            items: items,
            onSelected: picked.add,
          ),
        );
        final sheet = platform == _iPhone;
        await tap(tester, find.byTooltip('Show menu'));
        expect(find.byType(CupertinoActionSheet),
            sheet ? findsOneWidget : findsNothing);
        expect(find.byType(PopupMenuItem<String>),
            sheet ? findsNothing : findsNWidgets(3));
        // Of the row it belongs to, which the sheet covers.
        expect(find.text('Bill Drill'), sheet ? findsOneWidget : findsNothing);
        // A sheet has no greyed-out lines.
        expect(find.text('Export'), sheet ? findsNothing : findsOneWidget);
        expect(colorOf(tester, 'Delete'), theme.colorScheme.error);
        expect(colorOf(tester, 'Edit'), isNot(theme.colorScheme.error));

        await tap(tester, find.text('Delete'));
        expect(picked, ['delete'], reason: '$platform');
        expect(find.text('Delete'), findsNothing);
      }
    });

    testWidgets('Cancel and a tap outside pick nothing', (tester) async {
      final picked = <String>[];
      await pump(
        tester,
        _iPhone,
        (_) => AppMenuButton<String>(items: items, onSelected: picked.add),
      );
      for (final close in [
        () => tester.tap(find.text('Cancel')),
        () => tester.tapAt(const Offset(10, 10)),
      ]) {
        await tap(tester, find.byTooltip('Show menu'));
        expect(find.byType(CupertinoActionSheet), findsOneWidget);
        await close();
        await tester.pumpAndSettle();
        expect(find.byType(CupertinoActionSheet), findsNothing);
      }
      expect(picked, isEmpty);
    });
  });

  group('AppPickerTile', () {
    /// The language row: null is one of the values.
    Future<List<String?>> show(
      WidgetTester tester,
      TargetPlatform platform,
      String? value,
    ) async {
      final picked = <String?>[];
      await pump(
        tester,
        platform,
        (_) => AppPickerTile<String?>(
          title: 'Language',
          value: value,
          options: const [
            (null, 'System'),
            ('en', 'English'),
            ('de', 'Deutsch'),
          ],
          onChanged: picked.add,
        ),
      );
      return picked;
    }

    testWidgets('is a dropdown on Android', (tester) async {
      final picked = await show(tester, _android, 'en');
      await tap(tester, find.byType(DropdownButton<String?>));
      await tap(tester, find.text('System').last);
      expect(picked, [null]);
    });

    testWidgets('a choice that is gone from the list breaks nothing',
        (tester) async {
      final picked = await show(tester, _iPhone, 'xx');
      await tap(tester, find.text('Language'));
      expect(find.byIcon(Icons.check), findsNothing);
      await tap(tester, find.text('Deutsch'));
      expect(picked, ['de']);
    });

    testWidgets('is a row with a sheet on iPhone, the choice checked',
        (tester) async {
      final picked = await show(tester, _iPhone, 'en');
      expect(find.byType(DropdownButton<String?>), findsNothing);
      // The row shows the choice, and the whole row takes the tap.
      expect(find.text('English'), findsOneWidget);
      await tap(tester, find.text('Language'));
      final checked = find.ancestor(
        of: find.byIcon(Icons.check),
        matching: find.byType(CupertinoActionSheetAction),
      );
      expect(find.descendant(of: checked, matching: find.text('English')),
          findsOneWidget);
      await tap(tester, find.text('System'));
      expect(picked, [null], reason: 'null is a choice');

      await tap(tester, find.text('Language'));
      await tap(tester, find.text('Cancel'));
      expect(picked, [null], reason: 'Cancel is none');
    });
  });

  group('AppTextField', () {
    Future<TextEditingController> show(
      WidgetTester tester,
      TargetPlatform platform, {
      String? error,
      int? maxLength,
      ValueChanged<String>? onSubmitted,
    }) async {
      final controller = TextEditingController(text: '2.04');
      addTearDown(controller.dispose);
      await pump(
        tester,
        platform,
        // In a list, as on the pages: a row of it is one element to a screen
        // reader, but for what asks to be one of its own.
        (_) => ListView(
          children: [
            AppTextField(
              controller: controller,
              label: 'Time',
              helper: 'From 0 to 9',
              error: error,
              suffix: 's',
              maxLength: maxLength,
              inputFormatters: [FilteringTextInputFormatter.deny('x')],
              onSubmitted: onSubmitted,
            ),
          ],
        ),
      );
      return controller;
    }

    testWidgets('is the field of the platform, with the same words',
        (tester) async {
      for (final platform in _platforms) {
        final sent = <String>[];
        final controller =
            await show(tester, platform, maxLength: 6, onSubmitted: sent.add);
        final iPhone = platform == _iPhone;
        final field = find.byType(iPhone ? CupertinoTextField : TextField);
        expect(field, findsOneWidget);
        expect(find.byType(InputDecorator),
            iPhone ? findsNothing : findsOneWidget);
        for (final words in ['Time', 'From 0 to 9', 's', '4/6']) {
          expect(find.text(words), findsOneWidget, reason: '$platform $words');
        }
        await tester.enterText(field, '1x2');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(controller.text, '12', reason: '$platform');
        expect(sent, ['12'], reason: '$platform');
        expect(find.text('2/6'), findsOneWidget, reason: '$platform');
      }
    });

    testWidgets('an error takes the place of the hint below, in red',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final platform in _platforms) {
        await show(tester, platform, error: 'Too long');
        // An element of its own to a screen reader.
        final said = find.bySemanticsLabel('Too long');
        expect(said, findsOneWidget, reason: '$platform');
        expect(
          tester
              .getSemantics(said)
              .getSemanticsData()
              .flagsCollection
              .isTextField,
          isFalse,
          reason: '$platform',
        );
        final scheme = Theme.of(tester.element(find.text('Time'))).colorScheme;
        expect(find.text('From 0 to 9'), findsNothing);
        expect(colorOf(tester, 'Too long'), scheme.error, reason: '$platform');
      }
      semantics.dispose();
    });

    testWidgets('says its label to VoiceOver, once', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, _iPhone);
      // One node: the label, the unit and what is in the field.
      final label = find.bySemanticsLabel(RegExp('^Time'));
      expect(label, findsOneWidget);
      final data = tester.getSemantics(label).getSemanticsData();
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.value, '2.04');
      semantics.dispose();
    });

    testWidgets(
        'on a page a tap beside it closes the keyboard, not in a dialog',
        (tester) async {
      // Issue #160.
      for (final platform in _platforms) {
        for (final page in [true, false]) {
          final reason = '$platform, on a page: $page';
          final one = TextEditingController();
          final two = TextEditingController();
          addTearDown(one.dispose);
          addTearDown(two.dispose);
          var tapped = 0;
          await pump(
            tester,
            platform,
            (_) => Column(
              children: [
                AppTextField(controller: one, boxed: page),
                AppTextField(controller: two, boxed: page, maxLines: 3),
                const SizedBox(height: 40, child: Text('Beside')),
                TextButton(
                  onPressed: () => tapped++,
                  child: const Text('Button'),
                ),
              ],
            ),
          );
          final field = find.byType(EditableText);
          await tap(tester, field.first);
          expect(tester.testTextInput.isVisible, isTrue, reason: reason);
          // From one field to the next it stays up.
          await tester.tap(field.last);
          expect(tester.testTextInput.isVisible, isTrue, reason: reason);
          await tester.pumpAndSettle();
          expect(tester.testTextInput.isVisible, isTrue, reason: reason);

          await tap(tester, find.text('Beside'));
          expect(tester.testTextInput.isVisible, !page, reason: reason);

          // And a button beside it still takes the tap.
          await tap(tester, field.first);
          await tap(tester, find.text('Button'));
          expect(tapped, 1, reason: reason);
          expect(tester.testTextInput.isVisible, !page, reason: reason);
        }
      }
    });

    testWidgets("on Android a back swipe's touch leaves the keyboard to it",
        (tester) async {
      // The system takes the touch over, and the app sees it cancelled. Back
      // then closes the keyboard; with that gone already it would leave the
      // page.
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pump(
        tester,
        _android,
        (_) => AppTextField(controller: controller, boxed: true),
      );
      await tap(tester, find.byType(TextField));
      expect(tester.testTextInput.isVisible, isTrue);

      final finger = await tester.startGesture(const Offset(2, 500));
      await tester.pump(const Duration(milliseconds: 50));
      await finger.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await finger.cancel();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tapAt(const Offset(2, 500));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('its edge is seen on a page', (tester) async {
      for (final brightness in Brightness.values) {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        final theme = await pump(
          tester,
          _iPhone,
          (_) => AppTextField(controller: controller),
          brightness: brightness,
        );
        final box = tester
            .widget<CupertinoTextField>(find.byType(CupertinoTextField))
            .decoration!;
        final edge = (box.border! as Border).top.color;
        expect(
            _contrast(edge, theme.colorScheme.surface), greaterThanOrEqualTo(3),
            reason: '$brightness');
      }
    });
  });

  group('AppSegments', () {
    Future<List<int>> show(WidgetTester tester, TargetPlatform platform) async {
      final picked = <int>[];
      var selected = 1;
      await pump(
        tester,
        platform,
        (_) => StatefulBuilder(
          builder: (_, setState) => AppSegments<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('One')),
              ButtonSegment(value: 2, label: Text('Two')),
              ButtonSegment(
                value: 3,
                icon: Icon(Icons.north_east),
                tooltip: 'Top right',
              ),
            ],
            selected: selected,
            onChanged: (v) {
              picked.add(v);
              setState(() => selected = v);
            },
          ),
        ),
      );
      return picked;
    }

    /// The iOS control has each label twice. The first is the one that shows,
    /// the other keeps its size.
    Color? shown(WidgetTester tester, String label) => tester
        .widget<RichText>(find
            .descendant(
              of: find.text(label, skipOffstage: false),
              matching: find.byType(RichText, skipOffstage: false),
              skipOffstage: false,
            )
            .first)
        .text
        .style
        ?.color;

    testWidgets('is the control of the platform and picks once',
        (tester) async {
      for (final platform in _platforms) {
        final picked = await show(tester, platform);
        final iPhone = platform == _iPhone;
        expect(find.byType(CupertinoSlidingSegmentedControl<int>),
            iPhone ? findsOneWidget : findsNothing);
        expect(find.byType(SegmentedButton<int>),
            iPhone ? findsNothing : findsOneWidget);
        await tap(tester, find.text('Two').first);
        await tap(tester, find.text('Two').first);
        expect(picked, [2], reason: '$platform');
      }
    });

    testWidgets('on iPhone the selected label is paper on ink (issue #121)',
        (tester) async {
      await show(tester, _iPhone);
      final scheme =
          Theme.of(tester.element(find.byType(AppSegments<int>))).colorScheme;
      final control = tester.widget<CupertinoSlidingSegmentedControl<int>>(
          find.byType(CupertinoSlidingSegmentedControl<int>));
      expect(control.thumbColor, scheme.onSurface);
      expect(shown(tester, 'One'), scheme.surface);
      expect(shown(tester, 'Two'), scheme.onSurface);
      await tap(tester, find.text('Two').first);
      expect(shown(tester, 'One'), scheme.onSurface);
      expect(shown(tester, 'Two'), scheme.surface);
    });

    testWidgets('a label can be read while the thumb is dragged over it',
        (tester) async {
      final picked = await show(tester, _iPhone);
      final scheme =
          Theme.of(tester.element(find.byType(AppSegments<int>))).colorScheme;
      final from = tester.getCenter(find.text('One').first);
      final to = tester.getCenter(find.text('Two').first);
      final finger = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 1; i <= 5; i++) {
        await finger.moveTo(Offset.lerp(from, to, i / 5)!);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(picked, isEmpty, reason: 'nothing is picked before the lift');
      expect(shown(tester, 'Two'), scheme.surface);
      expect(shown(tester, 'One'), scheme.onSurface);
      await finger.up();
      await tester.pumpAndSettle();
      expect(picked, [2]);
    });

    testWidgets('an icon has its name for VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, _iPhone);
      expect(find.bySemanticsLabel('Top right'), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('the progress bar and the spinner are the ones of the platform',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final platform in _platforms) {
      await pump(
        tester,
        platform,
        (_) => const Column(
          children: [
            AppProgressBar(value: 0.4),
            CircularProgressIndicator.adaptive(),
          ],
        ),
      );
      final iPhone = platform == _iPhone;
      for (final apple in [
        CupertinoLinearActivityIndicator,
        CupertinoActivityIndicator,
      ]) {
        expect(find.byType(apple), iPhone ? findsOneWidget : findsNothing);
      }
      expect(find.byType(LinearProgressIndicator),
          iPhone ? findsNothing : findsOneWidget);
      expect(tester.getSemantics(find.byType(AppProgressBar)).value,
          startsWith('40'),
          reason: '$platform');
    }
    semantics.dispose();
  });

  testWidgets('the tab bar is the one of the platform', (tester) async {
    for (final platform in _platforms) {
      final tapped = <int>[];
      await pump(
        tester,
        platform,
        (_) => AppNavigationBar(
          selectedIndex: 0,
          onDestinationSelected: tapped.add,
        ),
      );
      final iPhone = platform == _iPhone;
      expect(
          find.byType(CupertinoTabBar), iPhone ? findsOneWidget : findsNothing);
      expect(
          find.byType(NavigationBar), iPhone ? findsNothing : findsOneWidget);
      await tester.tap(find.text('History'));
      expect(tapped, [3], reason: '$platform');
    }
  });

  group('The theme on iPhone', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in [false, true]) {
        final name =
            '${brightness.name}${highContrast ? ', high contrast' : ''}';

        testWidgets('$name: a switch is ink when on, grey when off',
            (tester) async {
          for (final on in [true, false]) {
            final theme = await pump(
              tester,
              _iPhone,
              (_) => Switch.adaptive(value: on, onChanged: (_) {}),
              brightness: brightness,
              highContrast: highContrast,
            );
            await tester.pumpAndSettle();
            final scheme = theme.colorScheme;
            final painted = <Color>[];
            expect(
              find.byType(Switch),
              paints
                ..everything((method, arguments) {
                  if (method == #drawRRect) {
                    painted.add((arguments[1] as Paint).color);
                  }
                  return true;
                }),
            );
            final track = on ? scheme.onSurface : kMiddleGrey;
            final thumb = on ? scheme.surface : Colors.white;
            // Compared as they show: a switch blends its colours.
            expect(painted.first.toARGB32(), track.toARGB32(),
                reason: 'on: $on');
            expect(painted.last.toARGB32(), thumb.toARGB32(),
                reason: 'on: $on');
            // Seen on the page, and the thumb on the track.
            expect(_contrast(track, scheme.surface), greaterThanOrEqualTo(3));
            expect(_contrast(thumb, track), greaterThanOrEqualTo(3));
          }
        });

        testWidgets('$name: the selected tab stands out', (tester) async {
          final theme = await pump(
            tester,
            _iPhone,
            (_) => AppNavigationBar(
              selectedIndex: 3,
              onDestinationSelected: (_) {},
            ),
            brightness: brightness,
            highContrast: highContrast,
          );
          final bar = theme.colorScheme.surfaceContainer;
          // History has one icon only, so its colour has to tell.
          final selected = colorOf(tester, 'History')!;
          final other = colorOf(tester, 'Drills')!;
          expect(_contrast(selected, bar), greaterThan(_contrast(other, bar)));
          expect(_contrast(other, bar), greaterThanOrEqualTo(4.5));
        });
      }
    }

    group('a slider', () {
      late List<int> values;

      /// A slider at 50 of 100, in a list as on every page of the app: the
      /// list wants the finger too, so the slider can't have it at once.
      Future<void> show(
        WidgetTester tester,
        TargetPlatform platform, {
        TextDirection direction = TextDirection.ltr,
        int value = 50,
      }) async {
        values = [];
        await pump(
          tester,
          platform,
          (_) => Directionality(
            textDirection: direction,
            child: ListView(
              children: [
                SettingsIntSlider(
                  label: 'Sensitivity',
                  value: value,
                  min: 0,
                  max: 100,
                  step: 1,
                  unit: percentUnit,
                  onChanged: values.add,
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        );
      }

      /// Drags [distance] to the side from [grip] beside the middle of the
      /// slider, as a finger does it: in steps, and without resting first.
      Future<void> drag(
        WidgetTester tester, {
        required double grip,
        required double speed,
        double distance = 120,
      }) async {
        const tick = Duration(microseconds: 16667);
        final step = speed / 60 * distance.sign;
        final finger = await tester.startGesture(
          tester.getCenter(find.byType(AppSlider)) + Offset(grip, 0),
        );
        var time = Duration.zero;
        for (var x = 0.0; x.abs() < distance.abs(); x += step) {
          time += tick;
          await tester.pump(tick);
          await finger.moveBy(Offset(step, 0), timeStamp: time);
        }
        await finger.up(timeStamp: time);
        await tester.pumpAndSettle();
      }

      testWidgets('follows a finger on its thumb at any speed', (tester) async {
        for (final platform in _platforms) {
          for (final speed in [100.0, 300.0, 800.0, 2000.0]) {
            for (final grip in [-20.0, -10.0, 0.0, 10.0, 20.0]) {
              for (final way in [-1, 1]) {
                await show(tester, platform);
                await drag(tester,
                    grip: grip, speed: speed, distance: 120.0 * way);
                expect(
                  values.isEmpty ? 0 : (values.last - 50) * way,
                  greaterThan(5),
                  reason: '$platform, $speed px/s, $grip beside the middle, '
                      'way $way',
                );
              }
            }
          }
        }
      });

      testWidgets('on iPhone is moved by its thumb, which need not be hit',
          (tester) async {
        // Issue #160: 44 to each side of its middle will do.
        for (final (direction, value) in [
          for (final direction in TextDirection.values)
            for (final value in [0, 50, 100]) (direction, value),
        ]) {
          for (final beside in [-60, -48, -40, -20, 0, 20, 40, 48, 60]) {
            for (final way in [-1, 1]) {
              await show(tester, _iPhone, direction: direction, value: value);
              final track = tester.getSize(find.byType(AppSlider)).width - 44;
              final right = direction == TextDirection.ltr ? 1 : -1;
              final thumb = (value - 50) / 100 * track * right;
              final up = way * right;
              final reason = '$direction, from $value, $beside beside the '
                  'thumb, way $way';
              await drag(tester,
                  grip: thumb + beside, speed: 300, distance: 120.0 * way);
              // At an end there is no way further, and no slider beside it.
              if (beside.abs() > 44 ||
                  value + up < 0 ||
                  value + up > 100 ||
                  (thumb + beside).abs() > track / 2 + 22) {
                expect(values, isEmpty, reason: reason);
                continue;
              }
              // By the distance dragged: no jump to the finger.
              expect((values.last - value) * up, closeTo(120 / track * 100, 5),
                  reason: reason);
              expect((values.first - value) * up, inInclusiveRange(1, 6),
                  reason: reason);
            }
          }
        }
      });

      testWidgets('on iPhone a tap or a scroll changes nothing',
          (tester) async {
        for (final platform in _platforms) {
          final changes = platform == _iPhone ? isEmpty : isNotEmpty;
          for (final grip in [-60.0, 15.0, 30.0, 60.0]) {
            await show(tester, platform);
            final at =
                tester.getCenter(find.byType(AppSlider)) + Offset(grip, 0);
            await tester.tapAt(at);
            await tester.pumpAndSettle();
            expect(values, changes, reason: '$platform, tap at $grip');
          }
        }
        // Resting a moment first, as a thumb does before it scrolls.
        await show(tester, _iPhone);
        final finger = await tester.startGesture(
            tester.getCenter(find.byType(AppSlider)) + const Offset(30, 0));
        await tester.pump(const Duration(milliseconds: 300));
        for (var i = 0; i < 10; i++) {
          await finger.moveBy(const Offset(1, -10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await tester.pumpAndSettle();
        expect(values, isEmpty);
      });

      testWidgets('on iPhone a tap does not pull a value to the half second',
          (tester) async {
        final changes = <int>[];
        final ends = <int>[];
        await pump(
          tester,
          _iPhone,
          (_) => SettingsIntSlider(
            label: 'Fixed delay',
            // Comes back from Flutter's slider as 1400.0000000000002, which
            // counts as a change there.
            value: 1400,
            min: 0,
            max: 10000,
            step: 100,
            unit: countUnit,
            magnet: 500,
            onChanged: changes.add,
            onChangeEnd: ends.add,
          ),
        );
        final box = tester.getRect(find.byType(AppSlider));
        final thumb = Offset(
          box.left + 22 + 0.14 * (box.width - 44),
          box.center.dy,
        );
        for (final beside in [0.0, 30.0]) {
          await tester.tapAt(thumb + Offset(beside, 0));
          await tester.pumpAndSettle();
        }
        expect(changes, isEmpty);
        expect(ends, isEmpty);
        // Dragged, it is: and the end is told once.
        await tester.dragFrom(thumb, const Offset(80, 0));
        await tester.pumpAndSettle();
        expect(changes, isNotEmpty);
        expect(ends, hasLength(1));
      });

      testWidgets('on iPhone goes back to where a drag began', (tester) async {
        final values = <double>[];
        var value = 50.0;
        await pump(
          tester,
          _iPhone,
          (_) => StatefulBuilder(
            builder: (_, set) => AppSlider(
              value: value,
              min: 0,
              max: 100,
              divisions: 100,
              onChanged: (v) => set(() => values.add(value = v)),
            ),
          ),
        );
        final finger = await tester.startGesture(
            tester.getCenter(find.byType(AppSlider)) + const Offset(30, 0));
        for (final step in [20.0, 40.0, 40.0, -40.0, -40.0, -20.0]) {
          await finger.moveBy(Offset(step, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await tester.pumpAndSettle();
        expect(values.first, greaterThan(50));
        expect(values.last, 50);
      });

      testWidgets('a screen reader still moves it in steps', (tester) async {
        final semantics = tester.ensureSemantics();
        for (final platform in _platforms) {
          await show(tester, platform);
          tester.semantics
              .increase(find.semantics.byAction(SemanticsAction.increase));
          await tester.pump();
          expect(values, isNotEmpty, reason: '$platform');
          expect(values.last, greaterThan(50), reason: '$platform');
        }
        semantics.dispose();
      });
    });

    testWidgets('a held button fades, and nothing spreads from it',
        (tester) async {
      final theme = await pump(
        tester,
        _iPhone,
        (_) => TextButton(onPressed: () {}, child: const Text('Save')),
      );
      expect(theme.splashFactory, NoSplash.splashFactory);
      double opacity() => tester
          .widget<AnimatedOpacity>(find.ancestor(
            of: find.text('Save'),
            matching: find.byType(AnimatedOpacity),
          ))
          .opacity;
      expect(opacity(), 1);
      final finger =
          await tester.startGesture(tester.getCenter(find.text('Save')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(), lessThan(0.5));
      await finger.up();
      await tester.pumpAndSettle();
      expect(opacity(), 1);
    });
  });

  test('Android gets none of the iPhone theme', () {
    for (final brightness in Brightness.values) {
      final theme = buildAppTheme(
        brightness,
        highContrast: false,
        platform: _android,
      );
      expect(theme.splashFactory, isNot(NoSplash.splashFactory));
      expect(theme.appBarTheme.toolbarHeight, isNull);
      expect(theme.appBarTheme.centerTitle, isNull);
      expect(theme.sliderTheme.thumbShape, isNull);
      expect(theme.sliderTheme.allowedInteraction, isNull);
      for (final style in [
        theme.textButtonTheme.style,
        theme.filledButtonTheme.style,
        theme.outlinedButtonTheme.style,
        theme.iconButtonTheme.style,
      ]) {
        expect(style, isNull);
      }
      expect(theme.adaptationMap, isEmpty);
    }
  });
}
