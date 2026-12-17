// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/models/drill_link.dart';
import 'package:simple_shot_timer/providers/drill_inbox_provider.dart';
import 'package:simple_shot_timer/services/incoming_links.dart';

const _code = '1.S.I.Free_fire.9HJZ';

class _Links implements IncomingLinks {
  _Links([this.initial]);

  String? initial;
  final controller = StreamController<String>.broadcast();

  @override
  String? takeInitial() {
    final link = initial;
    initial = null;
    return link;
  }

  @override
  Stream<String> get links => controller.stream;
}

void main() {
  group('DrillLink', () {
    test('the code sits behind the #, where no server sees it', () {
      final link = DrillLink.forCode(_code);
      expect(link, 'https://simpleshottimer.com/d#$_code');
      final uri = Uri.parse(link);
      expect(uri.path, '/d');
      expect(uri.hasQuery, isFalse);
      expect(uri.fragment, _code);
      expect(DrillLink.codeOf(link), _code);
    });

    test('reads the links of the app\'s own page', () {
      for (final link in [
        'https://simpleshottimer.com/d#$_code',
        'https://simpleshottimer.com/d/#$_code',
        // What trackers add on the way is skipped.
        'https://simpleshottimer.com/d?utm_source=chat&fbclid=x#$_code',
        'https://simpleshottimer.com/d/?o=1#$_code',
        'HTTPS://SimpleShotTimer.com/d#$_code',
      ]) {
        expect(DrillLink.codeOf(link), _code, reason: link);
      }
      // The page without a drill: a link of this kind, with nothing in it.
      expect(DrillLink.codeOf('https://simpleshottimer.com/d'), '');
      expect(DrillLink.codeOf('https://simpleshottimer.com/d/'), '');
      expect(DrillLink.codeOf('https://simpleshottimer.com/d?x=1'), '');
      expect(DrillLink.codeOf('https://simpleshottimer.com/d#'), '');
      // What is behind the # is handed on as it is; the decoder judges it.
      expect(
        DrillLink.codeOf('https://simpleshottimer.com/d#<b>%41'),
        '<b>%41',
      );
    });

    test('takes no other address for one', () {
      for (final link in [
        '',
        '/',
        '/d#$_code',
        _code,
        'http://simpleshottimer.com/d#$_code',
        'https://www.simpleshottimer.com/d#$_code',
        'https://simpleshottimer.com.evil.example/d#$_code',
        'https://evil.example/https://simpleshottimer.com/d#$_code',
        'https://simpleshottimer.com@evil.example/d#$_code',
        'https://simpleshottimer.com:8443/d#$_code',
        'https://simpleshottimer.com/D#$_code',
        'https://simpleshottimer.com/download#$_code',
        'https://simpleshottimer.com/de/#$_code',
        'https://simpleshottimer.com/d/x#$_code',
        'https://simpleshottimer.com/privacy/',
        'https://simpleshottimer.com/#$_code',
        'simpleshottimer://d#$_code',
        'intent://simpleshottimer.com/d#$_code',
        'content://cc.jami.simpleshottimer/d#$_code',
        'file:///d#$_code',
        'javascript:alert(1)',
        'https://simpleshottimer.com/d#${'A' * DrillLink.maxTextLength}',
      ]) {
        expect(DrillLink.codeOf(link), isNull, reason: link);
      }
    });

    test('finds the code in what a user pasted', () {
      expect(DrillLink.codeOfPasted(_code), _code);
      expect(DrillLink.codeOfPasted('  $_code \n'), _code);
      expect(DrillLink.codeOfPasted(DrillLink.forCode(_code)), _code);
      expect(
        DrillLink.codeOfPasted(
          'Try this one:\nhttps://simpleshottimer.com/d#$_code\nSee you',
        ),
        _code,
      );
      // Nothing to try: nothing there, another site's address, or a text
      // with a gap in it.
      expect(DrillLink.codeOfPasted(''), isNull);
      expect(DrillLink.codeOfPasted('   '), isNull);
      expect(DrillLink.codeOfPasted('https://evil.example/d#$_code'), isNull);
      expect(DrillLink.codeOfPasted('www.example.com/x://y'), isNull);
      expect(DrillLink.codeOfPasted('1.S.I Free_fire'), isNull);
      expect(
        DrillLink.codeOfPasted('A' * (DrillLink.maxTextLength + 1)),
        isNull,
      );
    });

    test('a sentence may go on behind a pasted link, or end with it', () {
      const link = 'https://simpleshottimer.com/d#$_code';
      for (final text in [
        'My drill ($link).',
        '$link.',
        '$link, try it',
        '"$link"',
        '$link!',
        '$link\u3000next',
        '$link\u2028next',
        // The bare code at the end of a sentence.
        '$_code.',
        '$_code)',
      ]) {
        expect(DrillLink.codeOfPasted(text), _code, reason: text);
      }
      // A code never ends in a mark, so nothing of a real one is cut off.
      expect(DrillLink.codeOfPasted('$_code...'), _code);
    });

    test('no pasted text makes it throw', () {
      // A capital I with a dot becomes two characters in small letters.
      // Looking for the link in a lower-cased copy of the text put every
      // position behind it off, and with enough of them past the end.
      const dotted = '\u0130';
      for (final count in [1, 29, 30, 31, 200]) {
        final text = '${dotted * count} https://simpleshottimer.com/d#$_code';
        expect(DrillLink.codeOfPasted(text), _code, reason: '$count');
        expect(DrillLink.codeOf('${dotted * count}$text'), isNull);
      }
      final random = Random(92);
      const pieces = [
        'https://simpleshottimer.com/d',
        'HTTPS://SIMPLESHOTTIMER.COM/d',
        'https://simpleshottimer.com',
        '#',
        '?',
        '/',
        ' ',
        '.',
        '~',
        '%',
        dotted,
        '\u00DF',
        '\u3000',
        '\n',
        'A',
        '1.S.I.A.0000',
        '://',
      ];
      for (var i = 0; i < 20000; i++) {
        final text = [
          for (var n = random.nextInt(12); n > 0; n--)
            pieces[random.nextInt(pieces.length)],
        ].join();
        try {
          DrillLink.codeOfPasted(text);
          DrillLink.codeOf(text);
        } catch (error) {
          fail('threw $error for ${text.codeUnits}');
        }
      }
    });
  });

  group('DrillInbox', () {
    ProviderContainer container(_Links links) {
      final c = ProviderContainer(overrides: [
        incomingLinksProvider.overrideWithValue(links),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('holds the link the app was started with, once', () {
      final links = _Links('https://simpleshottimer.com/d#$_code');
      final c = container(links);
      expect(c.read(drillInboxProvider), _code);
      c.read(drillInboxProvider.notifier).done(_code);
      expect(c.read(drillInboxProvider), isNull);
      expect(links.takeInitial(), isNull);
    });

    test(
        'starts empty when the app was opened by its icon, or by an address '
        'that is not a drill link', () {
      expect(container(_Links()).read(drillInboxProvider), isNull);
      for (final link in [
        '/',
        '/settings',
        'https://simpleshottimer.com/privacy/',
        'content://media/external/file/1',
        'https://evil.example/d#$_code',
      ]) {
        expect(container(_Links(link)).read(drillInboxProvider), isNull,
            reason: link);
      }
    });

    test('takes drill links that arrive while it runs and drops the rest',
        () async {
      final links = _Links();
      final c = container(links);
      expect(c.read(drillInboxProvider), isNull);

      links.controller.add('https://evil.example/d#$_code');
      links.controller.add('intent://simpleshottimer.com/d#$_code');
      await pumpEventQueue();
      expect(c.read(drillInboxProvider), isNull);

      links.controller.add('https://simpleshottimer.com/d#$_code');
      await pumpEventQueue();
      expect(c.read(drillInboxProvider), _code);
    });

    test('keeps one code, the newest', () {
      final c = container(_Links());
      final inbox = c.read(drillInboxProvider.notifier);

      inbox.receiveCode('first');
      inbox.receiveCode('second');
      expect(c.read(drillInboxProvider), 'second');

      // Done with the older one: the newer one stays.
      inbox.done('first');
      expect(c.read(drillInboxProvider), 'second');
      inbox.done('second');
      expect(c.read(drillInboxProvider), isNull);

      // The same link opened again later is taken again.
      inbox.receiveCode('second');
      expect(c.read(drillInboxProvider), 'second');
    });
  });

  group('PlatformIncomingLinks', () {
    testWidgets(
        'claims every route the system pushes, so the Navigator is '
        'never asked for a page named like a link', (tester) async {
      final links = PlatformIncomingLinks();
      addTearDown(() => WidgetsBinding.instance.removeObserver(links));
      final seen = <String>[];
      final subscription = links.links.listen(seen.add);
      addTearDown(subscription.cancel);
      // The app as it is built: a home page and no named routes. A route
      // it were asked to push would throw.
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('home'),
      ));

      // As the engine reports a link opened while the app runs.
      final handled = await tester.binding.handlePushRoute(
        'https://simpleshottimer.com/d#$_code',
      );
      await tester.pump();

      expect(handled, isTrue);
      expect(seen, ['https://simpleshottimer.com/d#$_code']);
      expect(tester.takeException(), isNull);
      // Started by its icon: there is no first link.
      expect(links.takeInitial(), isNull);
    });

    testWidgets(
        'keeps a link that is pushed before anyone listens, as iOS may '
        'do for the link it starts the app with', (tester) async {
      final links = PlatformIncomingLinks();
      addTearDown(() => WidgetsBinding.instance.removeObserver(links));
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('home'),
      ));

      final handled = await tester.binding.handlePushRoute(
        'https://simpleshottimer.com/d#$_code',
      );
      await tester.pump();

      // Claimed all the same: iOS would open an unclaimed link in Safari.
      expect(handled, isTrue);
      expect(tester.takeException(), isNull);
      // The inbox, built later, finds it as the first link, once.
      final c = ProviderContainer(
        overrides: [incomingLinksProvider.overrideWithValue(links)],
      );
      addTearDown(c.dispose);
      expect(c.read(drillInboxProvider), _code);
      expect(links.takeInitial(), isNull);

      // From then on links come in as they arrive.
      await tester.binding.handlePushRoute(
        'https://simpleshottimer.com/d#second',
      );
      await tester.pump();
      expect(c.read(drillInboxProvider), 'second');
      expect(links.takeInitial(), isNull);
    });
  });
}
