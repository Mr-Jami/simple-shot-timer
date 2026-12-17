// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/drill_link.dart';
import '../services/incoming_links.dart';

/// Where links from outside come in. Overridden in `main()` with the
/// platform's; without that nothing ever arrives.
final incomingLinksProvider =
    Provider<IncomingLinks>((ref) => const NoIncomingLinks());

/// The one shared drill that waits for its preview (issue #92): its code,
/// which is the text behind a link's `#` or what the user pasted. It is
/// unread; the preview decodes it, and says so if it is no code at all.
///
/// It holds one code, the newest: a link opened after another replaces the
/// one before it. Nothing in here is ever saved, applied or started; the
/// user does that from the preview, or not. And nothing is kept across a
/// restart: a code not looked at is gone with the app.
class DrillInbox extends Notifier<String?> {
  @override
  String? build() {
    final source = ref.watch(incomingLinksProvider);
    final subscription = source.links.listen(receiveLink);
    // Not awaited: cancelling a broadcast subscription completes at once.
    ref.onDispose(subscription.cancel);
    final first = source.takeInitial();
    return first == null ? null : DrillLink.codeOf(first);
  }

  /// An address the system opened the app with. Only a drill link of the
  /// app's own site counts; any other address, whoever sent it, is dropped
  /// without a word. The address is never opened or fetched.
  void receiveLink(String link) {
    final code = DrillLink.codeOf(link);
    if (code != null) receiveCode(code);
  }

  /// A code to show next, in place of one that still waits.
  void receiveCode(String code) => state = code;

  /// [code] has been dealt with: saved, or turned down. A different one
  /// that came in meanwhile stays.
  void done(String code) {
    if (state == code) state = null;
  }
}

final drillInboxProvider =
    NotifierProvider<DrillInbox, String?>(DrillInbox.new);
