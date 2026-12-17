// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/widgets.dart';

/// The addresses the system opens the app with (issue #92): a link that
/// Android (App Links) or iOS (Universal Links) hands over instead of
/// showing it in the browser.
///
/// What comes out is text from outside: any page and, on Android, any other
/// app can start the app with any address. The one reader, `DrillInbox`,
/// takes a drill link of the app's own site and drops everything else.
abstract class IncomingLinks {
  /// The address the app was started with, once; null from then on, and
  /// when it was started without one.
  String? takeInitial();

  /// The addresses that arrive while the app runs.
  Stream<String> get links;
}

/// For tests and anything else that runs without the platform.
class NoIncomingLinks implements IncomingLinks {
  const NoIncomingLinks();

  @override
  String? takeInitial() => null;

  @override
  Stream<String> get links => const Stream.empty();
}

/// Listens on Flutter's own link support, which is on by default on both
/// platforms: no plugin and no native code.
///
/// The engine tells the framework about a link as a route to push. This
/// app has no named routes: left alone, the framework would ask the
/// Navigator for a page called like the link and fail. So this observer
/// must be asked before the framework's own one, which means it is made
/// before `runApp` (observers are asked in the order they registered), and
/// it claims every such push.
class PlatformIncomingLinks
    with WidgetsBindingObserver
    implements IncomingLinks {
  PlatformIncomingLinks() {
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    // On Android the address of a cold start arrives as the first route's
    // name instead. Without one it is the plain "/".
    final first = binding.platformDispatcher.defaultRouteName;
    if (first != Navigator.defaultRouteName) _initial = first;
  }

  String? _initial;
  final _links = StreamController<String>.broadcast();

  @override
  String? takeInitial() {
    final link = _initial;
    _initial = null;
    return link;
  }

  @override
  Stream<String> get links => _links.stream;

  @override
  Future<bool> didPushRouteInformation(
      RouteInformation routeInformation) async {
    final link = routeInformation.uri.toString();
    // iOS pushes the address of a cold start too, right after the first
    // frame. Should that ever be before anyone listens, the link is kept
    // as the one the app was started with instead of being lost.
    if (_links.hasListener) {
      _links.add(link);
    } else {
      _initial = link;
    }
    return true;
  }
}
