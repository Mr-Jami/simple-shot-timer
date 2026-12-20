// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_shot_timer/utils/reorder.dart';

void main() {
  group('moved (#108)', () {
    const list = ['a', 'b', 'c', 'd'];

    test('puts an entry at the place it is to have afterwards', () {
      expect(moved(list, 0, 2), ['b', 'c', 'a', 'd']);
      expect(moved(list, 3, 0), ['d', 'a', 'b', 'c']);
      expect(moved(list, 1, 3), ['a', 'c', 'd', 'b']);
      expect(moved(list, 2, 1), ['a', 'c', 'b', 'd']);
    });

    test('pulls a place outside the list into it', () {
      expect(moved(list, 1, 99), ['a', 'c', 'd', 'b']);
      expect(moved(list, 1, -5), ['b', 'a', 'c', 'd']);
    });

    test('leaves the list it was given alone', () {
      moved(list, 0, 3);
      expect(list, ['a', 'b', 'c', 'd']);
    });

    test('hands the same list back when there is nothing to move', () {
      expect(identical(moved(list, 2, 2), list), isTrue);
      expect(identical(moved(list, 3, 99), list), isTrue);
      expect(identical(moved(list, -1, 0), list), isTrue);
      expect(identical(moved(list, 4, 0), list), isTrue);
      final empty = <String>[];
      expect(identical(moved(empty, 0, 0), empty), isTrue);
    });
  });
}
