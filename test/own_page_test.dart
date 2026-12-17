// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/own_page.dart';

/// A page that closes or replaces itself when its work is over. By then the
/// preview of a shared drill may have opened above it (issue #92).
void main() {
  final work = GlobalKey();

  test('no page of the app closes itself with a pop once its work is over', () {
    // After an await a page checks that it is still there ("mounted") and
    // then closes: that is where a pop would hit whatever is on top by
    // then. The same goes for a page that hands over to the next one.
    final pop = RegExp(
      r'mounted\)\s*(\{\s*|return;\s*)?Navigator\.(of\(context\)\.)?pop\(',
    );
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (path.endsWith('utils/own_page.dart')) continue;
      final source = file.readAsStringSync();
      if (pop.hasMatch(source) || source.contains('.pushReplacement(')) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty);
  });

  Future<void> pumpWorking(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(key: work, body: const Text('working')),
            )),
            child: const Text('home'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
    expect(find.text('working'), findsOneWidget);
  }

  /// What opens over whichever page is showing.
  Future<void> openPreview(WidgetTester tester) async {
    showModalBottomSheet<void>(
      context: work.currentContext!,
      builder: (_) => const Text('preview'),
    );
    await tester.pumpAndSettle();
    expect(find.text('preview'), findsOneWidget);
  }

  Route<void> next() => MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('next')),
      );

  testWidgets('on top, a page closes itself', (tester) async {
    await pumpWorking(tester);
    closeOwnPage(work.currentContext!);
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('below a preview, the page goes and the preview stays',
      (tester) async {
    await pumpWorking(tester);
    await openPreview(tester);

    closeOwnPage(work.currentContext!);
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
    expect(find.text('preview'), findsOneWidget);

    // What is behind the preview once it closes is the page before.
    Navigator.of(tester.element(find.text('preview'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('preview'), findsNothing);
    expect(find.text('home').hitTestable(), findsOneWidget);
  });

  testWidgets('on top, a page gives its place to the next', (tester) async {
    await pumpWorking(tester);
    replaceOwnPage(work.currentContext!, next());
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
    expect(find.text('next'), findsOneWidget);

    Navigator.of(tester.element(find.text('next'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('below a preview, the next page takes its place there',
      (tester) async {
    await pumpWorking(tester);
    await openPreview(tester);

    replaceOwnPage(work.currentContext!, next());
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
    // The preview is still the page in front.
    expect(find.text('preview').hitTestable(), findsOneWidget);

    Navigator.of(tester.element(find.text('preview'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('preview'), findsNothing);
    expect(find.text('next').hitTestable(), findsOneWidget);
  });
}
