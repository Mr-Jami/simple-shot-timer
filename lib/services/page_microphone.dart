// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../utils/failures.dart';
import 'pcm_source.dart';
import 'shot_detector.dart';

/// What became of [PageMicrophone.open].
enum MicOpening {
  listening,

  /// The system does not allow the microphone.
  refused,
  failed,

  /// The page has it already, or let go of it before it was open (a refusal
  /// is still [refused]).
  calledOff,
}

/// The microphone of a page that listens while it shows: the mic test and
/// Auto-configure.
///
/// It is let go of when the page closes and when the app goes out of sight
/// (Home, another app, the screen off). Not when something only covers the
/// app, such as the notification shade or the question whether it may use
/// the microphone. A string does not use this: it goes on in the background.
class PageMicrophone {
  PageMicrophone(
    this._detector, {
    required this.onAnswer,
    required this.onLeave,
    this.onReturn,
  }) {
    _lifecycle = AppLifecycleListener(onHide: _hidden, onResume: _resumed);
  }

  final ShotDetector _detector;

  /// What the system said when the microphone was asked for.
  final void Function({required bool allowed}) onAnswer;

  /// The app goes out of sight while the page has the microphone.
  final VoidCallback onLeave;

  /// The app is back after an [onLeave].
  final VoidCallback? onReturn;

  late final AppLifecycleListener _lifecycle;
  Object? _owner;
  bool _left = false;
  bool _disposed = false;

  /// From [open] on, also while it is still opening.
  bool get held => _owner != null;

  /// Opens the microphone. [start] calls one of the detector's starts with
  /// the owner it is given.
  Future<MicOpening> open(Future<void> Function(Object owner) start) async {
    if (held) return MicOpening.calledOff;
    final owner = _owner = Object();
    MicOpening opening;
    try {
      await start(owner);
      opening = MicOpening.listening;
    } on MicPermissionDenied {
      opening = MicOpening.refused;
    } catch (error, stack) {
      logFailure('Starting the microphone', error, stack);
      opening = MicOpening.failed;
    }
    final calledOff = !identical(_owner, owner);
    if (!calledOff && opening != MicOpening.listening) _owner = null;
    if (_disposed || (calledOff && opening != MicOpening.refused)) {
      return MicOpening.calledOff;
    }
    // Counts even when called off: asking again on the way back would put
    // the same question twice.
    if (opening == MicOpening.refused) _left = false;
    if (opening != MicOpening.failed) {
      onAnswer(allowed: opening == MicOpening.listening);
    }
    return opening;
  }

  /// Lets go of the microphone, also when it is still opening. Never throws:
  /// the page can do nothing about a recorder that fails to close.
  Future<void> release() async {
    final owner = _owner;
    if (owner == null) return;
    _owner = null;
    try {
      await _detector.release(owner);
    } catch (error, stack) {
      logFailure('Closing the microphone', error, stack);
    }
  }

  void _hidden() {
    if (!held) return;
    _left = true;
    onLeave();
    unawaited(release());
  }

  void _resumed() {
    if (!_left) return;
    _left = false;
    onReturn?.call();
  }

  void dispose() {
    _disposed = true;
    _lifecycle.dispose();
    unawaited(release());
  }
}
