// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../i18n/app_localizations.dart';
import '../i18n/units.dart';
import '../models/enums.dart';
import '../models/shot.dart';
import '../models/timer_string.dart';
import '../providers/history_provider.dart';
import '../providers/providers.dart';
import '../providers/string_provider.dart';
import '../utils/own_page.dart';
import '../utils/shot_time.dart';
import '../widgets/adaptive/app_menu_button.dart';
import '../widgets/adaptive/app_text_field.dart';
import '../widgets/delete_semantics.dart';
import '../widgets/fitted_title.dart';
import '../widgets/load_failed.dart';
import '../widgets/shot_badge.dart';
import '../widgets/shot_time_dialog.dart';
import '../widgets/string_summary_grid.dart';
import 'csv_flows.dart';
import 'undo_flows.dart';
import 'video_flows.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, required this.stringId});
  final int stringId;

  /// How long after the last change to the label or the notes they are
  /// saved.
  static const autosaveDelay = Duration(milliseconds: 600);

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  /// The body holds what is typed. Delete in the top bar asks it to save
  /// first.
  final _body = GlobalKey<_ReviewBodyState>();

  /// Deletes the string and closes the page (issue #117). Undo is offered
  /// on the page below, where the string was opened from.
  Future<void> _delete() async {
    // What was typed a moment ago goes into the database first: Undo brings
    // the string back as the database held it. Read again too, so that no
    // read is left to come back empty while the page slides away.
    await _body.currentState?.saveNow();
    if (!mounted) return;
    deleteStringWithUndo(context, ref, widget.stringId);
    closeOwnPage(context);
  }

  @override
  Widget build(BuildContext context) {
    final stringId = widget.stringId;
    final stringAsync = ref.watch(stringByIdProvider(stringId));
    // A string discarded in the video editor (Choose video again) takes its
    // Review with it. The editor is still on top then, so this route is
    // removed rather than popped.
    ref.listen(stringByIdProvider(stringId), (previous, next) {
      if (previous?.valueOrNull != null &&
          next.hasValue &&
          next.value == null) {
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: FittedTitle(context.tr('review.title')),
        actions: [
          Builder(builder: (shareContext) {
            return IconButton(
              tooltip: context.tr('review.shareCsv'),
              icon: Icon(Icons.adaptive.share_outlined),
              onPressed: stringAsync.hasError
                  ? null
                  : () async {
                      final s = stringAsync.value;
                      if (s == null) return;
                      await shareCsv(
                        shareContext,
                        subject: context.tr('review.exportSubject',
                            args: {'id': s.id ?? ''}),
                        write: (exporter) => exporter.writeStringCsv(s),
                      );
                    },
            );
          }),
          // One entry, behind a menu: a slip beside Share must not delete.
          if (!stringAsync.hasError && stringAsync.value != null)
            AppMenuButton<bool>(
              onSelected: (_) => unawaited(_delete()),
              items: [
                AppMenuItem(
                  value: true,
                  label: context.tr('common.delete'),
                  destructive: true,
                ),
              ],
            ),
        ],
      ),
      body: stringAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator.adaptive(),
        ),
        error: (_, __) => LoadFailed(
          message: context.tr('review.loadFailed'),
          onRetry: () => ref.refresh(stringByIdProvider(stringId).future),
        ),
        data: (s) {
          if (s == null) {
            return Center(child: Text(context.tr('review.notFound')));
          }
          return _ReviewBody(
            key: _body,
            string: s,
            refreshing: stringAsync.isLoading,
          );
        },
      ),
    );
  }
}

/// What Review changes on a saved string.
typedef _Meta = ({String label, String notes, int penaltyMs});

_Meta _metaOf(TimerString s) =>
    (label: s.label ?? '', notes: s.notes ?? '', penaltyMs: s.penaltyMs);

class _ReviewBody extends ConsumerStatefulWidget {
  const _ReviewBody({
    super.key,
    required this.string,
    required this.refreshing,
  });
  final TimerString string;

  /// [string] is being read again and may be older than the database.
  final bool refreshing;

  @override
  ConsumerState<_ReviewBody> createState() => _ReviewBodyState();
}

/// The label and the notes are saved [ReviewScreen.autosaveDelay] after the
/// last change to them, and at once when the page closes, when the app goes
/// to the background and before "Choose video again" opens the editor. The
/// penalty is saved with every tap. There is no Save button, and the
/// keyboard of the notes has no Done key: a tap beside the field, or a
/// scroll, closes it.
///
/// A change to the shots (one added, deleted, or its time changed) shows at
/// once and is saved right after; see [_shotsAhead].
class _ReviewBodyState extends ConsumerState<_ReviewBody>
    with WidgetsBindingObserver {
  late final TextEditingController _labelCtrl =
      TextEditingController(text: widget.string.label ?? '');
  late final TextEditingController _notesCtrl =
      TextEditingController(text: widget.string.notes ?? '');
  late int _penaltyMs = widget.string.penaltyMs;

  /// What the database holds: as read, or as this page last saved it.
  late _Meta _saved;
  Timer? _autosave;
  Future<void> _saving = Future.value();

  /// A failed save is told once, until one works again.
  var _failureTold = false;

  /// The shots as this page has changed them, for as long as the string
  /// that was last read does not hold the change. A shot that was swiped
  /// away has to be gone from the list in the frame its swipe ends, before
  /// the write and the read after it are through.
  List<Shot>? _shotsAhead;

  /// Shot writes of this page that are not through yet, and the last of
  /// them: they run one after the other, in the order asked for.
  var _openShotWrites = 0;
  Future<void> _shotWrites = Future.value();

  // The last save runs while the page closes, when `ref` and `context` can
  // no longer be used. So can the Undo of a deleted shot.
  late final int _id;
  late final ProviderContainer _container;
  late ScaffoldMessengerState _messenger;
  late String _saveFailed;

  /// The string with the shots as the page shows them.
  TimerString get _string {
    final ahead = _shotsAhead;
    return ahead == null ? widget.string : widget.string.copyWith(shots: ahead);
  }

  /// The label, the notes and the penalty as the page shows them.
  _Meta get _shown => (
        label: _labelCtrl.text,
        notes: _notesCtrl.text,
        penaltyMs: _penaltyMs,
      );

  @override
  void initState() {
    super.initState();
    _id = widget.string.id!;
    _saved = _metaOf(widget.string);
    _container = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
    _saveFailed = context.tr('review.saveFailed');
  }

  /// The string was read again. After a save of this page it holds what
  /// [_saved] does, and the fields keep what was typed since. Anything else
  /// was saved elsewhere (the editor, through "Choose video again"): show
  /// it, or the next save here would write the old label, notes and penalty
  /// back.
  ///
  /// Not while a newer read is on its way: every save of this page starts
  /// one, so a read that finished before that save is never taken for
  /// something saved elsewhere.
  @override
  void didUpdateWidget(_ReviewBody old) {
    super.didUpdateWidget(old);
    if (widget.refreshing) return;
    // With no shot write open and no read on its way, the string is newer
    // than every shot write of this page and holds what was written. A
    // read that comes in while a write is open does not, and the shots
    // stay as the page has them.
    if (_openShotWrites == 0) _shotsAhead = null;
    final read = _metaOf(widget.string);
    if (read == _saved) return;
    if (read.label != _saved.label && _labelCtrl.text != read.label) {
      _labelCtrl.text = read.label;
    }
    if (read.notes != _saved.notes && _notesCtrl.text != read.notes) {
      _notesCtrl.text = read.notes;
    }
    if (read.penaltyMs != _saved.penaltyMs) _penaltyMs = read.penaltyMs;
    _saved = read;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // At the first sign of leaving the foreground: on Android "paused"
    // comes some 0.3 s or more after Home, and the app may be gone by then.
    if (state != AppLifecycleState.resumed) unawaited(_flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Back has saved already. This is for every other way the page goes.
    unawaited(_flush());
    _labelCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _saveSoon() {
    _autosave?.cancel();
    _autosave = Timer(ReviewScreen.autosaveDelay, _flush);
  }

  /// Saves the label, the notes and the penalty as they are now, unless
  /// they are saved already. One save at a time, in the order asked for.
  Future<void> _flush() {
    _autosave?.cancel();
    final meta = _shown;
    return _saving = _saving.then((_) => _save(meta));
  }

  Future<void> _save(_Meta meta) async {
    if (meta == _saved) return;
    try {
      final db = _container.read(databaseProvider);
      await db.updateStringMeta(
        _id,
        label: meta.label,
        notes: meta.notes,
        penaltyMs: meta.penaltyMs,
      );
    } catch (e, stack) {
      // Everything is caught: a throw would break the chain in [_saving]
      // and stop every later save. Only what is no Exception is reported,
      // as in the video editor.
      _reportUnlessException(e, stack);
      // The fields keep the text, and the next save tries again.
      if (!_failureTold && _messenger.mounted) {
        _failureTold = true;
        _messenger.showSnackBar(SnackBar(content: Text(_saveFailed)));
      }
      return;
    }
    // Together, with nothing awaited in between: see [didUpdateWidget].
    _saved = meta;
    _failureTold = false;
    _container.invalidate(stringByIdProvider(_id));
    _container.invalidate(historyProvider);
  }

  /// An Exception is a save that failed, and the page says so. Anything
  /// else is a fault in the app and is reported, as in the video editor.
  void _reportUnlessException(Object e, StackTrace stack) {
    if (e is Exception) return;
    FlutterError.reportError(FlutterErrorDetails(
      exception: e,
      stack: stack,
      library: 'review',
    ));
  }

  List<Widget> _buildShotRows(
    BuildContext context,
    ThemeData theme,
    TimerString s,
  ) {
    final multiCycle = s.cyclesWithShots.length > 1;
    final rows = <Widget>[];
    int? currentCycle;
    for (var i = 0; i < s.shots.length; i++) {
      final shot = s.shots[i];
      if (multiCycle && shot.cycleIndex != currentCycle) {
        currentCycle = shot.cycleIndex;
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(
            context.tr('review.cycleHeader',
                args: {'cycle': shot.cycleIndex}),
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              letterSpacing: 1,
            ),
          ),
        ));
      }
      // Position within the same cycle for the leading badge + split calc.
      final prev = i == 0 ? null : s.shots[i - 1];
      final sameCycle = prev != null && prev.cycleIndex == shot.cycleIndex;
      final split = sameCycle ? shot.timeMs - prev.timeMs : null;
      final cycleOrdinal = sameCycle ? _cycleOrdinal(s, i) : 1;
      rows.add(Dismissible(
        key: ValueKey('shot-${shot.id ?? i}-$i'),
        direction: DismissDirection.endToStart,
        background: Container(
          color: theme.colorScheme.errorContainer,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: const Icon(Icons.delete),
        ),
        onDismissed: (_) => _deleteShot(i),
        child: DeleteSemantics(
          onDelete: () => _deleteShot(i),
          child: ListTile(
            dense: true,
            leading: ShotBadge(ordinal: cycleOrdinal, manual: shot.manual),
            title: Text(
              context.seconds(shot.timeMs),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              split == null
                  ? context.tr('review.splitFirst')
                  : context.tr('review.splitOther', args: {
                      'seconds': (split / 1000).toStringAsFixed(2),
                    }),
            ),
            // The pencil is the hint, for the eye and for a screen reader.
            // The whole row takes the tap.
            trailing: Icon(
              Icons.edit_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
              semanticLabel: context.tr('review.changeTime'),
            ),
            onTap: () => _changeShotTime(i),
          ),
        ),
      ));
    }
    return rows;
  }

  int _cycleOrdinal(TimerString s, int globalIdx) {
    final cycle = s.shots[globalIdx].cycleIndex;
    var n = 0;
    for (var j = 0; j <= globalIdx; j++) {
      if (s.shots[j].cycleIndex == cycle) n++;
    }
    return n;
  }

  /// Deletes the shot at [index] of the list as it shows, and offers Undo
  /// (issue #117). By a swipe, or by the row's action for a screen reader.
  /// The row is gone before this returns.
  void _deleteShot(int index) {
    final shots = _string.shots;
    final shot = shots[index];
    final left = [...shots]..removeAt(index);
    unawaited(_writeShots([
      for (var i = 0; i < left.length; i++) left[i].copyWith(index: i),
    ]));
    showUndoSnack(
      _messenger,
      text: context.tr('review.shotDeleted'),
      onUndo: () => unawaited(_undoDelete(shot)),
    );
  }

  /// Puts [shot] back among the shots the string has by now, at its place
  /// by cycle and time. Not the list of before the delete: a shot that was
  /// added or changed since stays as it is. The Undo can come after the
  /// page has closed, so the shots are those the database holds, and a
  /// string that is gone by then gets nothing.
  Future<void> _undoDelete(Shot shot) {
    if (mounted) {
      setState(() => _shotsAhead = orderedShots([..._string.shots, shot]));
    }
    return _queueShotWrite(() async {
      final held = await _container.read(databaseProvider).getString(_id);
      return held == null ? null : orderedShots([...held.shots, shot]);
    });
  }

  Future<void> _addShot() async {
    final lastMs = _string.shots.isEmpty ? 0 : _string.shots.last.timeMs;
    final newMs = await showShotTimeDialog(
      context,
      title: context.tr('review.addShotTitle'),
      confirmLabel: context.tr('common.add'),
      // A little after the last shot. Held in the range first: a string the
      // old dialog broke ends at the largest integer, which takes no more.
      initialMs: lastMs.clamp(0, maxShotTimeMs) + 200,
    );
    if (newMs == null || !mounted) return;
    // The shots as they show now: one may have been deleted with the
    // dialog open.
    final shots = _string.shots;
    // Inherit the cycle of the existing tail so an "add shot" extends the
    // last captured cycle instead of silently dropping into a new one.
    final inheritedCycle = shots.isEmpty ? 1 : shots.last.cycleIndex;
    await _writeShots(orderedShots([
      ...shots,
      Shot(
        stringId: _id,
        index: shots.length,
        timeMs: newMs,
        manual: true,
        cycleIndex: inheritedCycle,
      ),
    ]));
  }

  /// Asks for another time for the shot at [index] (issue #118). The shot
  /// keeps its cycle and moves to its place by time. A time typed by hand
  /// is not one the microphone measured, so the shot shows as added by
  /// hand from then on.
  Future<void> _changeShotTime(int index) async {
    final picked = _string.shots[index];
    final newMs = await showShotTimeDialog(
      context,
      title: context.tr('review.changeTime'),
      confirmLabel: context.tr('common.save'),
      initialMs: picked.timeMs,
    );
    // Saved as the field showed it, the shot stays as it is. Not compared
    // with the shot's own time: a time the microphone measured has a digit
    // more than the field shows, and would come back rounded. A time past
    // the range is none the field can show, so the 999.99 s that stand in
    // for it are a change.
    final shown = parseShotTimeMs(shotTimeUnit.editText(picked.timeMs));
    if (newMs == null || newMs == shown || !mounted) return;
    // The shots as they are now, not as they were at the tap: a shot swiped
    // away is only deleted once its row has closed, and that can be with
    // this dialog open. Written back from the list of the tap, it would
    // return. [index] and the ids are of no use in the new list (every write
    // gives the shots new ids), so the shot is found by what a write keeps.
    final shots = _string.shots;
    final at = shots.indexWhere((s) =>
        s.cycleIndex == picked.cycleIndex &&
        s.timeMs == picked.timeMs &&
        s.manual == picked.manual);
    if (at < 0) return;
    await _writeShots(orderedShots([
      for (var i = 0; i < shots.length; i++)
        i == at ? shots[i].copyWith(timeMs: newMs, manual: true) : shots[i],
    ]));
  }

  /// Shows [shots] as the string's shots at once, and saves them. A save
  /// that fails says so, and the list is again the one last read.
  Future<void> _writeShots(List<Shot> shots) {
    if (mounted) setState(() => _shotsAhead = shots);
    return _queueShotWrite(() async => shots);
  }

  /// Saves the shots that [next] answers with, or nothing if it answers
  /// with null, after every shot write asked for before, and has the
  /// string read again.
  ///
  /// Through the container and the messenger kept for it: the page may have
  /// closed by the time the save is done.
  Future<void> _queueShotWrite(Future<List<Shot>?> Function() next) {
    _openShotWrites++;
    return _shotWrites = _shotWrites.then((_) async {
      var saved = false;
      try {
        final shots = await next();
        if (shots != null) {
          await _container.read(databaseProvider).replaceShots(_id, shots);
          saved = true;
        }
      } catch (e, stack) {
        // Everything is caught, as in [_save]: a throw would stop every
        // later shot write.
        _reportUnlessException(e, stack);
        showInPlace(_messenger, _saveFailed);
      }
      // Together, with nothing awaited in between: see [didUpdateWidget].
      _openShotWrites--;
      if (saved) {
        _container.invalidate(stringByIdProvider(_id));
        _container.invalidate(historyProvider);
      } else if (_openShotWrites == 0 && mounted) {
        // Nothing was written, so no read will come and take this back.
        setState(() => _shotsAhead = null);
      }
    });
  }

  /// Saves what the page holds and reads the string again: after this the
  /// database and the page agree. For what must not start from an older
  /// state: the video editor, and deleting the string, which Undo brings
  /// back as it was saved.
  Future<void> saveNow() async {
    await _flush();
    await _shotWrites;
    try {
      await _container.read(stringByIdProvider(_id).future);
    } catch (_) {
      // A read that fails shows on the page, and changes nothing here.
    }
  }

  /// A scroll of the page closes the keyboard. Not the list's own
  /// `keyboardDismissBehavior`: that one takes a scroll inside a long note
  /// for a scroll of the page.
  bool _closeKeyboard(ScrollUpdateNotification scroll) {
    final focus = FocusScope.of(context);
    if (scroll.depth == 0 &&
        scroll.dragDetails != null &&
        focus.hasFocus &&
        !focus.hasPrimaryFocus) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final s = _string;
    final theme = Theme.of(context);
    final dateFmt = DateFormat.yMMMd(context.dateLocale).add_jm();
    return PopScope<Object?>(
      // Back, the arrow or the gesture: saved while the page slides away,
      // so the list below shows the label at once.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(_flush());
      },
      child: SafeArea(
        top: false,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: _closeKeyboard,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                dateFmt.format(s.createdAt.toLocal()),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                s.isVideo
                    ? s.videoRecordedAt == null
                        ? context.tr('review.videoLine')
                        : context.tr('review.filmed', args: {
                            'date': dateFmt.format(s.videoRecordedAt!.toLocal()),
                          })
                    : context.tr('review.headerLine', args: {
                        'drill': s.drillMode.labelFor(context),
                        'delay': s.delayMode.labelFor(context),
                        'seconds': (s.delayUsedMs / 1000).toStringAsFixed(2),
                      }),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (s.isVideo)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.video_library_outlined),
                    label: Text(context.tr('review.chooseVideoAgain')),
                    onPressed: () async {
                      // The editor opens with what was typed here a moment
                      // ago, not with the string as it was last read.
                      await saveNow();
                      final saved =
                          await _container.read(stringByIdProvider(_id).future);
                      if (saved == null || !context.mounted) return;
                      await chooseVideoAgain(context, saved);
                    },
                  ),
                )
              else
                _DrillConfigChips(string: s),
              const SizedBox(height: 16),
              if (s.cyclesWithShots.length > 1)
                _PerCycleSummary(string: s)
              else
                StringSummaryGrid(string: s),
              const SizedBox(height: 16),
              AppTextField(
                controller: _labelCtrl,
                label: context.tr('review.label'),
                boxed: true,
                onChanged: (_) => _saveSoon(),
                // Done closes the keyboard: no reason to wait for the delay.
                onSubmitted: (_) => unawaited(_flush()),
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _notesCtrl,
                minLines: 2,
                maxLines: 4,
                label: context.tr('review.notes'),
                boxed: true,
                onChanged: (_) => _saveSoon(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('review.penalty', args: {
                        'seconds': (_penaltyMs / 1000).toStringAsFixed(2),
                      }),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _penaltyMs = (_penaltyMs - 1000).clamp(0, 1 << 30);
                      });
                      unawaited(_flush());
                    },
                    tooltip: context.tr('review.penaltyLess'),
                    icon: const Icon(Icons.remove),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() => _penaltyMs += 1000);
                      unawaited(_flush());
                    },
                    tooltip: context.tr('review.penaltyMore'),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const Divider(height: 32),
              Row(
                children: [
                  Text(
                    context.tr('review.shotsHeader',
                        args: {'count': s.shots.length}),
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _addShot,
                    icon: const Icon(Icons.add),
                    label: Text(context.tr('common.add')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (s.shots.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text(context.tr('review.noShots'))),
                )
              else
                ..._buildShotRows(context, theme, s),
            ],
          ),
        ),
      ),
    );
  }
}


/// Drill configuration recap shown under the date header. Renders one chip
/// per relevant config field for the drill mode the string was recorded
/// with — so reviewing a string makes the original setup unambiguous even
/// if the live settings have since changed.
class _DrillConfigChips extends StatelessWidget {
  const _DrillConfigChips({required this.string});
  final TimerString string;

  List<_ChipSpec> _specsFor(BuildContext context) {
    final s = string;
    String fmt(int ms) => context.seconds(ms, decimals: 1);
    switch (s.drillMode) {
      case DrillMode.standard:
        return const [];
      case DrillMode.stage:
        // pars[0].durationMs is the stage length (TimerNotifier writes a
        // single ParConfig for stage runs).
        final stageMs = s.pars.isNotEmpty ? s.pars.first.durationMs : null;
        return [
          if (stageMs != null)
            _ChipSpec(
              icon: Icons.timer,
              label: context.tr('review.config.stageDuration',
                  args: {'value': fmt(stageMs)}),
            ),
        ];
      case DrillMode.par:
        final parMs = s.pars.isNotEmpty ? s.pars.first.durationMs : null;
        return [
          if (parMs != null)
            _ChipSpec(
              icon: Icons.timer,
              label: context.tr('review.config.parDuration',
                  args: {'value': fmt(parMs)}),
            ),
          if ((s.parRepeatCount ?? 1) > 1)
            _ChipSpec(
              icon: Icons.repeat,
              label: context.tr('review.config.repeats',
                  args: {'count': s.parRepeatCount}),
            ),
          if ((s.parRepeatCount ?? 1) > 1 && (s.parIntervalMs ?? 0) > 0)
            _ChipSpec(
              icon: Icons.pause_circle_outline,
              label: context.tr('review.config.interval',
                  args: {'value': fmt(s.parIntervalMs!)}),
            ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final specs = _specsFor(context);
    if (specs.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final spec in specs)
          Chip(
            avatar: Icon(
              spec.icon,
              size: 16,
              color: theme.colorScheme.onSecondaryContainer,
            ),
            label: Text(spec.label),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
      ],
    );
  }
}

class _ChipSpec {
  const _ChipSpec({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Per-cycle aggregate panel shown for par-repeat strings, replacing the flat
/// summary grid. Each row is one cycle: total time, first-shot time, average
/// split, and shot count, all relative to that cycle's beep.
class _PerCycleSummary extends StatelessWidget {
  const _PerCycleSummary({required this.string});
  final TimerString string;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final cycle in string.cyclesWithShots)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(12),
              child: _CycleSummaryRow(string: string, cycle: cycle),
            ),
          ),
      ],
    );
  }
}

class _CycleSummaryRow extends StatelessWidget {
  const _CycleSummaryRow({required this.string, required this.cycle});
  final TimerString string;
  final int cycle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final splits = string.splitsForCycle(cycle);
    final avgSplit = splits.isEmpty
        ? null
        : splits.reduce((a, b) => a + b) ~/ splits.length;
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            context.tr('review.cycleHeader', args: {'cycle': cycle}),
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        Expanded(
          child: _CycleStat(
            label: context.tr('review.summary.total'),
            value: context.seconds(string.totalForCycle(cycle)),
          ),
        ),
        Expanded(
          child: _CycleStat(
            label: context.tr('review.summary.first'),
            value: context.seconds(string.firstShotForCycle(cycle)),
          ),
        ),
        Expanded(
          child: _CycleStat(
            label: context.tr('review.summary.average'),
            value: context.seconds(avgSplit),
          ),
        ),
        Expanded(
          child: _CycleStat(
            label: context.tr('review.summary.shots'),
            value: '${string.shotsForCycle(cycle).length}',
          ),
        ),
      ],
    );
  }
}

class _CycleStat extends StatelessWidget {
  const _CycleStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
