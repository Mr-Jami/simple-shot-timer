// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:flutter/services.dart';

/// Keeps a text field within [maxLength] characters by shortening what was
/// just put in (issue #108).
///
/// Flutter's own limit, [LengthLimitingTextInputFormatter] behind
/// `TextField.maxLength`, keeps the first [maxLength] characters of the
/// whole text. Text put in before the end so pushes the end out: a paste
/// into the second line of nearly full notes deletes their last words,
/// which are out of sight behind the keyboard. This one takes the overflow
/// from the end of the new part, where the user is looking, and leaves the
/// rest of the text as it was.
///
/// It goes before Flutter's limit, which then finds nothing to cut. As
/// there, characters are counted as a reader counts them, and a
/// composition that is not finished may run over the limit where the
/// platform's keyboards need that (everywhere but Android and Windows); it
/// is shortened when it ends.
class InsertLimitFormatter extends TextInputFormatter {
  const InsertLimitFormatter(this.maxLength) : assert(maxLength > 0);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final over = newValue.text.characters.length - maxLength;
    if (over <= 0) return newValue;
    if (newValue.composing.isValid && _compositionMayRunOver) return newValue;

    // The text the new part is told apart from. A composition that was
    // let run over the limit is new as a whole, so it is taken out first.
    final ranOver = oldValue.composing.isValid &&
        oldValue.text.characters.length > maxLength;
    final before = ranOver
        ? oldValue.composing.textBefore(oldValue.text) +
            oldValue.composing.textAfter(oldValue.text)
        : oldValue.text;

    // The new part is what lies between the characters both texts start
    // with and the ones both end with.
    final was = before.characters.toList();
    final now = newValue.text.characters.toList();
    var head = 0;
    while (head < was.length && head < now.length && was[head] == now[head]) {
      head++;
    }
    var tail = 0;
    while (tail < was.length - head &&
        tail < now.length - head &&
        was[was.length - 1 - tail] == now[now.length - 1 - tail]) {
      tail++;
    }

    // [before] is within the limit, so the new part holds all of the
    // overflow. Were it not, Flutter's limit after this one cuts the rest.
    final kept = math.max(0, now.length - tail - head - over);
    final start = now.take(head + kept).join().length;
    final end = now.take(now.length - tail).join().length;
    final text = newValue.text;

    /// Where a place in the text is once `start..end` is cut out of it.
    int cut(int offset) => offset <= start
        ? offset
        : offset < end
            ? start
            : offset - (end - start);

    final composing = TextRange(
      start: cut(newValue.composing.start),
      end: cut(newValue.composing.end),
    );
    return TextEditingValue(
      text: text.substring(0, start) + text.substring(end),
      selection: newValue.selection.isValid
          ? newValue.selection.copyWith(
              baseOffset: cut(newValue.selection.baseOffset),
              extentOffset: cut(newValue.selection.extentOffset),
            )
          : newValue.selection,
      composing: newValue.composing.isValid && !composing.isCollapsed
          ? composing
          : TextRange.empty,
    );
  }

  /// Whether this platform's fields wait for a composition to end before
  /// they hold it to the limit, as Flutter's own limit does by default.
  static bool get _compositionMayRunOver =>
      LengthLimitingTextInputFormatter.getDefaultMaxLengthEnforcement() ==
      MaxLengthEnforcement.truncateAfterCompositionEnds;
}
