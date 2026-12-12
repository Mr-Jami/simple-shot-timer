// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/timer_state.dart';
import 'watch_remote.dart';

/// A foreground-only remote. No queued commands or independent watch clock.
class WatchLink with WidgetsBindingObserver {
  static bool get isSupported => defaultTargetPlatform == TargetPlatform.iOS;

  WatchLink(
      {required this.read,
      required Future<void> Function() start,
      required this.stop,
      required this.screenReady,
      required this.canStart,
      this.runKeepAwake}) {
    remote = WatchRemote(read: read, start: start, stop: stop, ready: ready);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'command') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        expires = args['expires'] as int;
        try {
          final result = await remote.command(args['action'] as String);
          await publish();
          return result;
        } finally {
          expires = null;
        }
      }
      return null;
    });
    WidgetsBinding.instance.addObserver(this);
    heartbeat = Timer.periodic(const Duration(seconds: 1), (_) => publish());
    // First heartbeat runs after the shell has mounted.
  }
  static const channel = MethodChannel('cc.jami.simpleshottimer/watch');
  final TimerState Function() read;
  final Future<void> Function() stop;
  final bool Function() screenReady;
  final bool Function() canStart;
  final bool Function()? runKeepAwake;
  late final WatchRemote remote;
  Timer? heartbeat;
  int? expires;
  bool get foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  Future<bool> ready() async =>
      (expires == null || DateTime.now().millisecondsSinceEpoch <= expires!) &&
      foreground &&
      screenReady() &&
      (await channel.invokeMethod<bool>('ready') ?? false);
  bool _disposed = false;
  Map<String, Object>? _lastMeaningful;

  /// Timer/route/settings events, excluding the high-frequency display clock.
  void stateChanged() {
    if (!_disposed) unawaited(publish(onlyChanges: true));
  }

  Future<void> publish({bool onlyChanges = false}) async {
    if (_disposed) return;
    try {
      final s = read();
      final meaningful = <String, Object>{
        'phase': s.phase.name,
        'runKeepAwake': runKeepAwake?.call() ?? false,
        'ready': foreground && screenReady(),
        'canStart': canStart(),
        'count': s.shotCount,
        'first': s.firstShotMs ?? -1,
        'total': s.lastShot?.timeMs ?? -1,
        'split': s.lastSplitMs ?? -1,
        'error': s.error ?? '',
      };
      if (onlyChanges && mapEquals(_lastMeaningful, meaningful)) return;
      _lastMeaningful = meaningful;
      await channel
          .invokeMethod('state', {...meaningful, 'elapsed': s.elapsedMs});
    } on PlatformException {
      /* Companion not available. */
    } on MissingPluginException {/* Other platforms/tests. */}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Invalidate readiness immediately. Native also gates every message.
    unawaited(publish());
  }

  void dispose() {
    _disposed = true;
    heartbeat?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    channel.setMethodCallHandler(null);
  }
}
