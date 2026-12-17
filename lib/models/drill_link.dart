// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

/// The link a drill code travels in (issue #92):
/// `https://simpleshottimer.com/d#<code>`.
///
/// The code sits behind the `#`. That part of an address is never sent to a
/// web server, so a link that is opened in a browser, previewed by a chat
/// app or run through a link checker tells the website nothing about the
/// drill.
///
/// Nothing here opens or fetches an address. A link is only ever text that
/// a code is cut out of.
abstract final class DrillLink {
  /// Scheme and host, which are spelled in any case, and the path, which is
  /// not.
  static const String _site = 'https://simpleshottimer.com';
  static const String _path = '/d';

  /// Longer texts are not looked at. Room for the longest code, the address
  /// in front of it and a chat message around both.
  static const int maxTextLength = 4096;

  static String forCode(String code) => '$_site$_path#$code';

  /// The code in [link], if it is a link of this kind: what follows the
  /// `#`, unchecked, or an empty text when nothing does. Null for any other
  /// address, another site's above all, and for a text that is no address.
  ///
  /// A query is skipped (`/d?utm_source=...#code`): trackers add those on
  /// the way. Whether the code is one is for `DrillCode.decode` to say.
  static String? codeOf(String link) {
    if (link.length > maxTextLength || !_siteAt(link, 0)) return null;
    var rest = link.substring(_site.length);
    if (!rest.startsWith(_path)) return null;
    rest = rest.substring(_path.length);
    if (rest.startsWith('/')) rest = rest.substring(1);
    if (rest.isEmpty) return '';
    if (rest.startsWith('?')) {
      final hash = rest.indexOf('#');
      return hash < 0 ? '' : rest.substring(hash + 1);
    }
    return rest.startsWith('#') ? rest.substring(1) : null;
  }

  /// The code in what a user pasted: a link of this kind, alone or inside a
  /// longer message, or a bare code. Null when there is nothing to try: an
  /// empty text, or the address of some other page. Never throws.
  static String? codeOfPasted(String pasted) {
    if (pasted.length > maxTextLength) return null;
    final text = pasted.trim();
    if (text.isEmpty) return null;
    for (var at = 0; at + _site.length <= text.length; at++) {
      if (!_siteAt(text, at) || !text.startsWith(_path, at + _site.length)) {
        continue;
      }
      var end = at;
      while (end < text.length && _inLink(text.codeUnitAt(end))) {
        end++;
      }
      return codeOf(_withoutTail(text.substring(at, end)));
    }
    // Any other address is not ours to read, and a text with a gap or a
    // character no code has is no code.
    if (text.contains('://') || !text.codeUnits.every(_inLink)) return null;
    return _withoutTail(text);
  }

  /// Whether the site's address stands at [at] in [text]. Its letters count
  /// in either case, compared one by one: lower-casing the whole text first
  /// can change its length, and with that every position in it.
  static bool _siteAt(String text, int at) {
    if (at + _site.length > text.length) return false;
    for (var i = 0; i < _site.length; i++) {
      var unit = text.codeUnitAt(at + i);
      if (unit >= 0x41 && unit <= 0x5A) unit += 0x20;
      if (unit != _site.codeUnitAt(i)) return false;
    }
    return true;
  }

  /// A character a link or a code can have in it: any that shows and is
  /// not a space, of the plain Latin set.
  static bool _inLink(int unit) => unit > 0x20 && unit < 0x7F;

  /// [text] without what a sentence puts behind a link: a full stop, a
  /// bracket, a quotation mark. A code ends in a letter or a digit.
  static String _withoutTail(String text) {
    var end = text.length;
    while (end > 0 && !_isLetterOrDigit(text.codeUnitAt(end - 1))) {
      end--;
    }
    return text.substring(0, end);
  }

  static bool _isLetterOrDigit(int unit) =>
      (unit >= 0x30 && unit <= 0x39) ||
      (unit >= 0x41 && unit <= 0x5A) ||
      (unit >= 0x61 && unit <= 0x7A);
}
