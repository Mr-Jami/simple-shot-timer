// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

/// The one owner of the screen's wake lock (issue #90). The screen stays on
/// for as long as anyone holds it: a run, a video export, the "Keep screen
/// awake" setting. Each of them says [hold] and [release] for itself, and
/// the switch behind this goes off only when the last one has let go: a
/// release by one never undoes a hold by another.
///
/// The switch is asked one call at a time, and each call goes by who holds
/// when its turn comes, not by who held when it was asked for. A hold and a
/// release that cross can only end the right way round.
///
/// A switch that fails stops nobody: neither [hold] nor [release] throws. A
/// timer whose screen dims is still a timer, and an export still an export.
/// The next call tries the switch again.
class ScreenWake {
  ScreenWake(this._switchScreen);

  /// Switches the wake lock itself; see `RunEnvironment.setKeepAwake`.
  final Future<void> Function(bool on) _switchScreen;

  final _holders = <Object>{};

  /// What the switch was last told. Null after a call that failed: nothing
  /// is known of the screen then, and the next call is made whatever it has
  /// to say.
  bool? _on = false;

  /// The call to the switch that is under way, or the last one made.
  Future<void> _last = Future.value();

  /// Keeps the screen on until [holder] releases it. Done when the switch
  /// has been asked, whether it took it or not.
  ///
  /// Asks the switch even if the screen is on already: a run or an export
  /// that starts is the moment it counts, and nothing here would know of a
  /// screen that was let go behind this owner's back.
  Future<void> hold(Object holder) {
    _holders.add(holder);
    return _apply(assure: true);
  }

  /// Lets go of what [holder] holds, and of nothing else: from one that
  /// holds nothing this changes nothing.
  Future<void> release(Object holder) {
    if (!_holders.remove(holder)) return Future.value();
    return _apply();
  }

  /// Tells the switch what holds now, once the call before it is over.
  /// Nothing is said twice, unless a hold wants to be sure ([assure]) of a
  /// screen that is on; one that has let go again by its turn does not.
  Future<void> _apply({bool assure = false}) {
    return _last = _last.then((_) async {
      final on = _holders.isNotEmpty;
      if (on == _on && !(on && assure)) return;
      _on = null;
      try {
        await _switchScreen(on);
        _on = on;
      } catch (_) {
        // Stays null, for the next call to try again.
      }
    });
  }
}
