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
      required Future<void> Function(Future<bool> Function() ready) start,
      required this.stop,
      required this.screenReady,
      required this.canStart,
      this.playlistActive,
      this.micRefused,
      this.runKeepAwake}) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'command') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        // An older setup must never borrow a newer command's deadline.
        final id = args['id'] as String;
        final expires = args['expires'] as int;
        final action = args['action'] as String;
        // A playlist owns START/NEXT, but the watch may still stop a drill.
        Future<bool> ready() async =>
            await _ready(id, expires) &&
            (action != 'start' || !_playingPlaylist);
        final remote = WatchRemote(
          read: _snapshot,
          start: () => start(ready),
          stop: stop,
          ready: () async => await ready() && (action != 'start' || canStart()),
        );
        final result = await remote.command(action);
        await publish();
        return result;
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
  final bool Function()? playlistActive;
  final bool Function()? micRefused;
  bool get _playingPlaylist => playlistActive?.call() ?? false;

  TimerState _snapshot() {
    final state = read();
    if (micRefused?.call() ?? false) {
      return state.copyWith(error: 'mic.refused');
    }
    if (state.error == null && state.saveFailure != null) {
      return state.copyWith(error: 'errors.saveFailed');
    }
    return state;
  }

  Timer? heartbeat;
  bool get foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  Future<bool> _ready(String id, int expires) async {
    bool available() => !_disposed && foreground && screenReady();
    final remaining = expires - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0 || !available()) return false;
    try {
      final current = await channel
          .invokeMethod<bool>('ready', id)
          .timeout(Duration(milliseconds: remaining), onTimeout: () => false);
      return current == true &&
          available() &&
          DateTime.now().millisecondsSinceEpoch < expires;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  bool _disposed = false;
  Map<String, Object>? _lastMeaningful;

  /// Timer/route/settings events, excluding the high-frequency display clock.
  void stateChanged() {
    if (!_disposed) unawaited(publish(onlyChanges: true));
  }

  Future<void> publish({bool onlyChanges = false}) async {
    if (_disposed) return;
    try {
      final s = _snapshot();
      final meaningful = <String, Object>{
        'phase': s.phase.name,
        'runKeepAwake': runKeepAwake?.call() ?? false,
        'ready': foreground && screenReady(),
        'canStart': !_playingPlaylist && canStart(),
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
