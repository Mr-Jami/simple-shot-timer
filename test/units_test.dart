// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/i18n/units.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/par_config.dart';
import 'package:simple_shot_timer/models/shot.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/widgets/drill_controls.dart';
import 'package:simple_shot_timer/widgets/shot_time_dialog.dart';
import 'package:simple_shot_timer/widgets/string_summary_grid.dart';
import 'package:simple_shot_timer/widgets/string_tile.dart';

/// Issue #132: a History row in Russian read "6.49с" on the left and "6.49s"
/// on the right. The unit of a value comes from the translations, wherever
/// the value is shown.
void main() {
  // AppLocalizations caches its JSON per test; see date_locale_test.
  setUp(rootBundle.clear);

  /// Pumps what [build] makes in [code], once that language has loaded.
  Future<BuildContext> pumpIn(
    WidgetTester tester,
    String code,
    Widget Function(BuildContext context) build,
  ) async {
    BuildContext? loaded;
    await tester.pumpWidget(MaterialApp(
      locale: Locale(code),
      supportedLocales: [for (final l in kSupportedAppLocales) Locale(l.code)],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(builder: (context) {
        if (context.dateLocale != code) return const SizedBox();
        loaded = context;
        return Scaffold(body: build(context));
      }),
    ));
    for (var i = 0; loaded == null && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(loaded, isNotNull, reason: 'the $code strings never loaded');
    await tester.pumpAndSettle();
    return loaded!;
  }

  testWidgets('a value has the unit of the language', (tester) async {
    for (final locale in kSupportedAppLocales) {
      final code = locale.code;
      final context = await pumpIn(tester, code, (_) => const SizedBox());
      final ru = code == 'ru';
      final (s, ms) = ru ? ('с', 'мс') : ('s', 'ms');
      final (hz, khz) = ru ? ('Гц', 'кГц') : ('Hz', 'kHz');

      expect(context.seconds(6490), '6.49$s');
      expect(context.seconds(2491, decimals: 3), '2.491$s');
      expect(context.seconds(-500), '-0.50$s');
      expect(context.seconds(null), '--');

      final seconds = context.secondsUnit();
      expect(seconds.format(2500), '2.5$s');
      expect(seconds.rangeHint(100, 30000), '0.1$s – 30.0$s');
      expect(seconds.parse('2,5$s'), 2500);
      expect(context.secondsUnit(decimals: 0).format(60000), '60$s');
      expect(context.secondsUnit(divisor: 1, decimals: 0).format(10), '10$s');
      expect(context.millisecondsUnit.format(80), '80$ms');
      expect(context.millisecondsUnit.rangeHint(20, 300), '20$ms – 300$ms');
      expect(context.hertzUnit.format(300), '300 $hz');
      expect(context.hertzUnit.format(6000), '6.0 $khz');
      expect(context.hertzUnit.rangeHint(50, 2000), '50 $hz – 2000 $hz');
      expect(context.hertzUnit.parse('6000 $hz'), 6000);
    }
  });

  TimerString string(int id, List<int> times, {DrillMode? mode}) => TimerString(
        id: id,
        createdAt: DateTime(2026, 12, 27, 12, id),
        drillMode: mode ?? DrillMode.standard,
        delayMode: DelayMode.fixed,
        delayUsedMs: 2000,
        pars: [
          if (mode != null) const ParConfig(enabled: true, durationMs: 2500),
        ],
        parRepeatCount: mode == DrillMode.par ? 3 : null,
        parIntervalMs: mode == DrillMode.par ? 4000 : null,
        shots: [
          for (final (i, ms) in times.indexed) Shot(index: i, timeMs: ms),
        ],
      );

  testWidgets('the Russian pages show one unit and counts for every number',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 3000);
    addTearDown(tester.view.reset);
    final context = await pumpIn(
      tester,
      'ru',
      (_) => SingleChildScrollView(
        child: Column(
          children: [
            StringTile(string: string(1, [900])),
            StringTile(string: string(2, [900, 1900, 2360])),
            StringTile(string: string(3, [900, 1210], mode: DrillMode.par)),
            StringTile(string: string(4, [], mode: DrillMode.stage)),
            StringSummaryGrid(string: string(5, [900, 1900, 2360])),
            for (final settings in const [
              AppSettings(
                drillMode: DrillMode.par,
                delayMode: DelayMode.random,
                parRepeatCount: 3,
              ),
              AppSettings(
                drillMode: DrillMode.stage,
                delayMode: DelayMode.fixed,
              ),
            ])
              DrillControls(
                config: DrillConfig.fromSettings(settings),
                onChange: (_) {},
              ),
          ],
        ),
      ),
    );
    showShotTimeDialog(context,
        title: 'Title', confirmLabel: 'OK', initialMs: 1700);
    await tester.pumpAndSettle();

    final shown = [
      for (final text in tester.widgetList<RichText>(find.byType(RichText)))
        text.text.toPlainText(),
    ];
    final latin = RegExp(r'\d ?(s|ms|Hz|kHz)(?![A-Za-z])');
    expect(shown.where(latin.hasMatch), isEmpty);

    // The same time on both sides of the row, and the count after a colon:
    // "3 выстрелов" was wrong, and so are "2 выстрелов" and "21 выстрелов".
    expect(shown, containsAll(['2.36с · выстрелов: 3', '2.36с']));
    expect(shown, contains('0.90с · 1 выстрел'));
    expect(shown, contains('1.21с · выстрелов: 2'));
    expect(shown, contains('сигналов: 3'));
    expect(shown, contains(endsWith('Par 2.5с ×3 /4.0с')));
    expect(shown, contains(endsWith('Stage 2.5с')));
    // A typed time and its range.
    expect(shown, contains('Диапазон: 0.00с – 999.99с'));
    final confirm = find.widgetWithText(FilledButton, 'OK');
    for (final (typed, valid) in [('1.7с', true), ('1.7x', false)]) {
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm).onPressed != null, valid,
          reason: typed);
    }
  });

  test('no unit is spelled out in the code of the pages', () {
    // lib/services writes none for the screen: file names, the CSV and
    // messages of errors keep theirs.
    final spelledOut = RegExp(
      r'''\}\s?(s|ms|Hz|kHz)(?![A-Za-z])|['"]\s?(s|ms|Hz|kHz)['"]''',
    );
    expect(r"'${formatSeconds(ms)}s'", matches(spelledOut));
    expect("suffix: ' Hz'", matches(spelledOut));
    final offenders = [
      for (final f
          in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.replaceAll(r'\', '/').startsWith('lib/services/'))
          for (final line in f.readAsLinesSync())
            if (!line.trimLeft().startsWith('//') && spelledOut.hasMatch(line))
              '${f.path}: ${line.trim()}',
    ];
    expect(offenders, isEmpty, reason: 'take it from i18n/units.dart');
  });
}
