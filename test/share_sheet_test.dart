// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/services/share_sheet.dart';

/// Shares share_plus answers late or never, as reported for iOS 26. Taps on
/// the app's own buttons are in csv_share_test and share_twice_test.
void main() {
  late List<Completer<void>> shares;
  setUp(() => shares = []);

  /// Shares once more. The answer comes when the test completes it.
  void share() => unawaited(oneShareSheet(() {
        final answer = Completer<void>();
        shares.add(answer);
        return answer.future;
      }));

  test('a share that is never answered blocks the next one only for a moment',
      () {
    fakeAsync((async) {
      share();
      async.elapse(const Duration(milliseconds: 1900));
      share();
      expect(shares, hasLength(1), reason: 'the sheet has just opened');

      async.elapse(const Duration(milliseconds: 200));
      share();
      expect(shares, hasLength(2), reason: 'no answer after 2 s');

      async.elapse(const Duration(seconds: 3));
    });
  });

  test('a late answer does not let a share through while a newer one is open',
      () {
    fakeAsync((async) {
      share();
      async.elapse(const Duration(milliseconds: 2100));
      share();
      expect(shares, hasLength(2));

      shares.first.complete();
      async.flushMicrotasks();
      share();
      expect(shares, hasLength(2), reason: 'the second sheet is still open');

      shares.last.complete();
      async.flushMicrotasks();
      share();
      expect(shares, hasLength(3), reason: 'the second sheet has closed');

      async.elapse(const Duration(seconds: 3));
    });
  });

  test('an error that arrives late still reaches the caller', () {
    fakeAsync((async) {
      final answer = Completer<void>();
      Object? error;
      oneShareSheet(() => answer.future).catchError((Object e) {
        error = e;
      });
      async.elapse(const Duration(seconds: 3));
      answer.completeError(StateError('late'));
      async.flushMicrotasks();
      expect(error, isStateError);
    });
  });
}
