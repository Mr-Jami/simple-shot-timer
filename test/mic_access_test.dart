// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_shot_timer/i18n/app_localizations.dart';
import 'package:simple_shot_timer/models/app_settings.dart';
import 'package:simple_shot_timer/models/custom_drill.dart';
import 'package:simple_shot_timer/models/drill_config.dart';
import 'package:simple_shot_timer/models/drill_playlist.dart';
import 'package:simple_shot_timer/models/enums.dart';
import 'package:simple_shot_timer/models/timer_string.dart';
import 'package:simple_shot_timer/providers/history_provider.dart';
import 'package:simple_shot_timer/providers/mic_access_provider.dart';
import 'package:simple_shot_timer/providers/playlist_player_provider.dart';
import 'package:simple_shot_timer/providers/providers.dart';
import 'package:simple_shot_timer/providers/settings_provider.dart';
import 'package:simple_shot_timer/screens/auto_configure_screen.dart';
import 'package:simple_shot_timer/screens/home_screen.dart';
import 'package:simple_shot_timer/screens/mic_test_screen.dart';
import 'package:simple_shot_timer/services/mic_access_service.dart';
import 'package:simple_shot_timer/services/pcm_source.dart';
import 'package:simple_shot_timer/services/settings_service.dart';
import 'package:simple_shot_timer/services/shot_detector.dart';
import 'package:simple_shot_timer/theme/app_theme.dart';
import 'package:simple_shot_timer/widgets/pill_button.dart';
import 'package:simple_shot_timer/widgets/playlist_bar.dart';
import 'package:simple_shot_timer/widgets/spoken_text.dart';

import 'roboto.dart';
import 'timer_harness.dart';

/// The microphone that is not allowed yet, or not any more (issues #105 and
/// #119): the reason before Android asks, and the panel that leads to the
/// system settings on the Timer, the mic test and auto-configure.
///
/// On Android, the platform of a widget test, unless a test says otherwise.

class _NoHistory extends HistoryNotifier {
  @override
  Future<List<TimerString>> build() async => const [];
}

/// A recorder for the two pages that use the detector itself.
class _FakePcmSource implements PcmSource, MicPermission {
  bool granted = true;
  bool failStart = false;
  bool recording = false;
  int starts = 0;

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<PcmSession> start() async {
    starts++;
    if (failStart) throw StateError('raw text of the recorder');
    recording = true;
    return const PcmSession(chunks: Stream.empty(), sampleRateHz: 44100);
  }

  @override
  Future<void> stop() async => recording = false;

  @override
  Future<void> dispose() async {}
}

/// A drill with a last beep: a playlist plays no other.
final _drill = CustomDrill(
  id: 1,
  name: 'Bill Drill',
  config: DrillConfig.fromSettings(const AppSettings(
      delayMode: DelayMode.instant, drillMode: DrillMode.par)),
);
const _routine = DrillPlaylist(id: 1, name: 'Routine', drillIds: [1]);

const _reason = 'The timer listens for your shots through the microphone. '
    'The sound is analysed on your phone and never recorded or sent anywhere.';
const _notStarted = 'Could not start the microphone. '
    'Close other apps that use it and try again.';
const _refused = 'The microphone is not allowed. '
    'The timer needs it to hear your shots.';

void main() {
  setUpAll(loadRoboto);
  // AppLocalizations caches its JSON per test; see nav_label_fit_test.
  setUp(rootBundle.clear);

  late _FakePcmSource recorder;
  setUp(() => recorder = _FakePcmSource());

  /// Pumps [page] on a small phone. [asked]: the system was asked for the
  /// microphone at some point before.
  Future<TimerHarness> pump(
    WidgetTester tester,
    Widget page, {
    bool asked = false,
    String code = 'en',
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({if (asked) 'mic_asked': true});
    final prefs = await SharedPreferences.getInstance();
    await SettingsService(prefs).saveDrills([_drill]);
    await SettingsService(prefs).savePlaylists([_routine]);
    final h = TimerHarness(prefs, overrides: [
      historyProvider.overrideWith(_NoHistory.new),
      shotDetectorProvider.overrideWithValue(
        ShotDetector(source: recorder, permission: recorder),
      ),
    ]);
    await h.container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(delayMode: DelayMode.instant));

    await tester.pumpWidget(UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light, highContrast: false),
        locale: Locale(code),
        supportedLocales: [
          for (final l in kSupportedAppLocales) Locale(l.code)
        ],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: page is HomeScreen
            ? Scaffold(
                body: page,
                // The room the tab bar takes in the app.
                bottomNavigationBar:
                    const SafeArea(child: SizedBox(height: 72)),
              )
            : page,
      ),
    ));
    // AppLocalizations reads its JSON from the asset bundle: real I/O.
    for (var i = 0; find.byWidget(page).evaluate().isEmpty && i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Out to the system settings and back.
  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  bool micAsked(TimerHarness h) =>
      h.container.read(settingsServiceProvider).micAsked;

  group('the first START', () {
    testWidgets('says why before the system asks', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess.allowed = false;

      await tap(tester, 'START');
      expect(find.text(_reason), findsOneWidget);
      expect(h.source.permissionChecks, 0, reason: 'not asked yet');
      expect(h.phase, TimerPhase.idle);

      await tap(tester, 'Continue');
      expect(find.text(_reason), findsNothing);
      expect(h.source.permissionChecks, 1);
      expect(h.phase, TimerPhase.running);
      await tap(tester, 'STOP');

      // Said once, whatever becomes of the permission.
      await tap(tester, 'START');
      expect(find.text(_reason), findsNothing);
      expect(h.phase, TimerPhase.running);
      await tap(tester, 'STOP');
    });

    testWidgets('left with Back starts nothing and says it again next time',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess.allowed = false;
      await tap(tester, 'START');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text(_reason), findsNothing);
      expect(h.source.permissionChecks, 0);
      expect(h.phase, TimerPhase.idle);
      expect(micAsked(h), isFalse);

      await tap(tester, 'START');
      expect(find.text(_reason), findsOneWidget);
    });

    testWidgets('tapped twice says it once, and stays', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess
        ..allowed = false
        ..lookupTakes = const Duration(milliseconds: 20);
      final start = tester.getCenter(find.text('START'));
      // Both before the first one has got its answer.
      await tester.tapAt(start);
      await tester.tapAt(start);
      await tester.pumpAndSettle();
      expect(find.text(_reason), findsOneWidget);
      // And one that lands beside the dialog.
      await tester.tapAt(start);
      await tester.pumpAndSettle();
      expect(find.text(_reason), findsOneWidget);
      expect(h.source.permissionChecks, 0);
    });

    testWidgets('says nothing when the microphone is allowed already',
        (tester) async {
      final h = await pump(tester, const HomeScreen());
      await tap(tester, 'START');
      expect(find.text(_reason), findsNothing);
      expect(h.phase, TimerPhase.running);
      expect(micAsked(h), isTrue, reason: 'not looked up at every START');
      await tap(tester, 'STOP');
    });

    testWidgets('does not run under what a tap has opened meanwhile',
        (tester) async {
      // Issue #160: whether the microphone is allowed takes a moment to look
      // up, and the screen of before is still there to be tapped.
      final h = await pump(tester, const HomeScreen());
      h.micAccess.lookupTakes = const Duration(milliseconds: 200);
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('Instant start'));
      await tester.pumpAndSettle();
      expect(find.text('Timer setup'), findsOneWidget);
      expect(h.phase, TimerPhase.idle);

      await tap(tester, 'Done');
      await tester.pumpAndSettle();
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 300));
      expect(h.phase, TimerPhase.running);
      await tap(tester, 'STOP');
    });

    testWidgets('says nothing where the platform cannot tell', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess.allowed = null;
      await tap(tester, 'START');
      expect(find.text(_reason), findsNothing);
      expect(h.phase, TimerPhase.running);
      await tap(tester, 'STOP');
    });

    testWidgets('leaves the reason to the system on iOS', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess.allowed = false;
      await tap(tester, 'START');
      expect(find.text(_reason), findsNothing);
      expect(h.source.permissionChecks, 1);
      await tap(tester, 'STOP');
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('of a playlist says why too', (tester) async {
      final h = await pump(tester, const HomeScreen());
      h.micAccess.allowed = false;
      _playRoutine(h);
      await tester.pumpAndSettle();
      await tap(tester, 'START');
      expect(find.text(_reason), findsOneWidget);
      expect(h.container.read(playlistPlayerProvider)!.launching, isFalse);
      await tap(tester, 'Continue');
      expect(h.phase, TimerPhase.running);
      await tap(tester, 'STOP');
    });
  });

  group('refused on the Timer', () {
    Future<TimerHarness> refuse(WidgetTester tester) async {
      final h = await pump(tester, const HomeScreen(), asked: true);
      h.micAccess.allowed = false;
      h.source.permissionGranted = false;
      await tap(tester, 'START');
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('a panel says so over START and leads to the settings',
        (tester) async {
      final h = await refuse(tester);
      expect(find.text(_refused), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(h.phase, TimerPhase.idle);
      expect(h.state.error, isNull);
      expect(h.env.awake, isFalse);
      expect(h.env.foreground, isFalse);
      expect(
        tester.getBottomLeft(find.text('Open settings')).dy,
        lessThan(tester.getTopLeft(find.byType(PillButton)).dy),
      );

      await tap(tester, 'Open settings');
      expect(h.micAccess.settingsOpened, 1);
      // Nothing has failed again, so nothing is said again.
      expect(tester.widget<SpokenText>(find.byType(SpokenText)).round, 0);
    });

    testWidgets('it goes once the microphone is allowed in the settings',
        (tester) async {
      final h = await refuse(tester);
      await leaveAndReturn(tester);
      expect(find.text(_refused), findsOneWidget, reason: 'nothing changed');

      h.micAccess.allowed = true;
      await leaveAndReturn(tester);
      expect(find.text(_refused), findsNothing);
      expect(h.source.permissionChecks, 1, reason: 'only looked, not asked');
      expect(h.phase, TimerPhase.idle, reason: 'the user taps START');
    });

    testWidgets('START asks again, and the panel holds still meanwhile',
        (tester) async {
      final h = await refuse(tester);
      h.source.permissionDelay = const Duration(milliseconds: 300);
      final at = tester.getTopLeft(find.text(_refused));
      await tester.tap(find.text('START'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.getTopLeft(find.text(_refused)), at);
      }
      expect(h.source.permissionChecks, 2);

      h.source.permissionGranted = true;
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 300));
      expect(h.phase, TimerPhase.running);
      expect(find.text(_refused), findsNothing);
      await tap(tester, 'STOP');
    });
  });

  group('on the pages of the shot detection settings', () {
    testWidgets('the mic test shows the panel, then listens once allowed',
        (tester) async {
      recorder.granted = false;
      final h = await pump(tester, const MicTestScreen());
      h.micAccess.allowed = false;
      expect(find.text(_refused), findsOneWidget);
      expect(find.textContaining('denied'), findsNothing);
      expect(micAsked(h), isTrue);
      await tap(tester, 'Open settings');
      expect(h.micAccess.settingsOpened, 1);

      await leaveAndReturn(tester);
      expect(recorder.starts, 0);

      recorder.granted = true;
      h.micAccess.allowed = true;
      await leaveAndReturn(tester);
      expect(find.text(_refused), findsNothing);
      expect(recorder.recording, isTrue);
      expect(recorder.starts, 1);
      await _close(tester);
    });

    testWidgets('a mic test that is allowed after a refused START starts once',
        (tester) async {
      final h = await pump(tester, const Scaffold(body: Text('Settings')));
      h.container.read(micRefusedProvider.notifier).answered(allowed: false);
      unawaited(tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => const MicTestScreen())));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_refused), findsNothing);
      expect(recorder.starts, 1);
      expect(find.text(_notStarted), findsNothing);
      await _close(tester);
    });

    testWidgets('auto-configure shows the panel, then waits for Start',
        (tester) async {
      recorder.granted = false;
      final h = await pump(tester, const AutoConfigureScreen());
      h.micAccess.allowed = false;
      expect(find.text(_refused), findsNothing);
      await tap(tester, 'Start');
      await tester.pumpAndSettle();
      expect(find.text(_refused), findsOneWidget);
      expect(find.textContaining('denied'), findsNothing);
      expect(find.text('Start'), findsOneWidget);

      recorder.granted = true;
      h.micAccess.allowed = true;
      await leaveAndReturn(tester);
      expect(find.text(_refused), findsNothing);
      expect(recorder.recording, isFalse);
      await tap(tester, 'Start');
      expect(recorder.recording, isTrue);
      await _close(tester);
    });

    testWidgets('the mic test scrolls to its end, clear of the system bar',
        (tester) async {
      recorder.granted = false;
      const bar = FakeViewPadding(bottom: 48 * 3);
      tester.view.padding = bar;
      tester.view.viewPadding = bar;
      await pump(tester, const MicTestScreen());
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      final tip = find.textContaining('Tip: gunshots');
      expect(tester.getRect(tip).bottom, lessThanOrEqualTo(640 - 48));
      await _close(tester);
    });

    testWidgets('a mic test that listens again no longer says it failed',
        (tester) async {
      recorder.failStart = true;
      final h = await pump(tester, const MicTestScreen());
      expect(find.text(_notStarted), findsOneWidget);
      h.container.read(micRefusedProvider.notifier).answered(allowed: false);

      recorder.failStart = false;
      await leaveAndReturn(tester);
      expect(recorder.recording, isTrue);
      expect(find.text(_notStarted), findsNothing);
      await _close(tester);
    });

    testWidgets('the mic test tries again on the spot', (tester) async {
      recorder.failStart = true;
      await pump(tester, const MicTestScreen());
      expect(recorder.starts, 1);

      // It still does not start: the panel stays, with its button.
      await tap(tester, 'Try again');
      expect(recorder.starts, 2);
      expect(find.text(_notStarted), findsOneWidget);

      recorder.failStart = false;
      await tap(tester, 'Try again');
      expect(recorder.recording, isTrue);
      expect(find.text(_notStarted), findsNothing);
      expect(find.text('Try again'), findsNothing);
      await _close(tester);
    });

    testWidgets('a mic test that is refused on the next try says only that',
        (tester) async {
      recorder.failStart = true;
      await pump(tester, const MicTestScreen());
      recorder.granted = false;
      await tap(tester, 'Try again');
      expect(find.text(_refused), findsOneWidget);
      expect(find.text(_notStarted), findsNothing);
      await _close(tester);
    });

    for (final page in const [MicTestScreen(), AutoConfigureScreen()]) {
      testWidgets('${page.runtimeType}: any other error is translated',
          (tester) async {
        recorder.failStart = true;
        await pump(tester, page, code: 'de');
        if (page is AutoConfigureScreen) await tap(tester, 'Start');
        expect(
          find.text('Mikrofon konnte nicht gestartet werden. Schließ andere '
              'Apps, die es benutzen, und versuch es noch einmal.'),
          findsOneWidget,
        );
        expect(find.textContaining('raw text'), findsNothing);
        expect(find.byIcon(Icons.mic_off), findsNothing, reason: 'no panel');
        await _close(tester);
      });
    }
  });

  group('fits a small phone with large text', () {
    for (final locale in kSupportedAppLocales) {
      final code = locale.code;
      String text(BuildContext context, String key) => context.tr(key);

      testWidgets('$code: the reason, and the panel under a playlist',
          (tester) async {
        final h =
            await pump(tester, const HomeScreen(), code: code, textScale: 1.3);
        h.micAccess.allowed = false;
        h.source.permissionGranted = false;
        _playRoutine(h);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();
        final home = tester.element(find.byType(HomeScreen));
        expect(find.text(text(home, 'mic.reason')), findsOneWidget);
        await tester.tap(find.text(text(home, 'mic.continue')));
        await tester.pumpAndSettle();
        expect(find.text(text(home, 'mic.refused')), findsOneWidget);
        expect(find.byType(PlaylistBar), findsOneWidget);
        // The playlist waits at its drill, ready for another START.
        final session = h.container.read(playlistPlayerProvider)!;
        expect(session.launching, isFalse);
        expect(session.stepDone, isFalse);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$code: the mic test and auto-configure', (tester) async {
        recorder.granted = false;
        await pump(tester, const MicTestScreen(), code: code, textScale: 1.3);
        expect(find.byIcon(Icons.mic_off), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _close(tester);

        final h = await pump(tester, const AutoConfigureScreen(),
            code: code, textScale: 1.3);
        h.container.read(micRefusedProvider.notifier).answered(allowed: false);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.mic_off), findsOneWidget);
        expect(tester.takeException(), isNull);
        // The line in the empty list is not squeezed out by the panel.
        final page = tester.element(find.byType(AutoConfigureScreen));
        final line = tester.getRect(find.text(text(page, 'autoConfig.empty')));
        expect(line.bottom, lessThanOrEqualTo(640));
        expect(line.top,
            greaterThan(tester.getRect(find.byType(FilledButton)).bottom));
      });
    }
  });

  for (final locale in kSupportedAppLocales) {
    final code = locale.code;
    testWidgets(
        '$code: with text at 200 % auto-configure keeps Start on screen',
        (tester) async {
      recorder.granted = false;
      await pump(tester, const AutoConfigureScreen(), code: code, textScale: 2);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(FilledButton)).bottom,
          lessThanOrEqualTo(640));
      // The way out can be reached, by scrolling where the texts are long.
      await tester.ensureVisible(find.byType(OutlinedButton));
      await tester.pumpAndSettle();
      expect(find.byType(OutlinedButton).hitTestable(), findsOneWidget);
    });

    testWidgets('$code: with text at 200 % auto-configure fits a failed start',
        (tester) async {
      recorder.failStart = true;
      await pump(tester, const AutoConfigureScreen(), code: code, textScale: 2);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      final page = tester.element(find.byType(AutoConfigureScreen));
      expect(
        find
            .text(page.tr('errors.micStartFailed'))
            .hitTestable(at: Alignment.topLeft),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(FilledButton)).bottom,
          lessThanOrEqualTo(640));
      await _close(tester);
    });

    testWidgets('$code: with text at 200 % the mic test fits a failed start',
        (tester) async {
      recorder.failStart = true;
      await pump(tester, const MicTestScreen(), code: code, textScale: 2);
      final page = tester.element(find.byType(MicTestScreen));
      expect(find.text(page.tr('common.tryAgain')).hitTestable(),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester);
    });
  }

  group('MicAccessService', () {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    Object? answer;

    setUp(() {
      calls.clear();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return answer;
      });
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    test('looks the permission up on Android without asking for it', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      answer = 1;
      expect(await MicAccessService().isAllowed(), isTrue);
      answer = 0;
      expect(await MicAccessService().isAllowed(), isFalse);
      expect(calls, ['checkPermissionStatus', 'checkPermissionStatus']);
    });

    test('cannot tell on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await MicAccessService().isAllowed(), isNull);
      expect(calls, isEmpty);
    });

    test('opens the system settings', () async {
      answer = true;
      await MicAccessService().openSettings();
      expect(calls, ['openAppSettings']);
    });

    test('a missing plugin is no error', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel, null);
      expect(await MicAccessService().isAllowed(), isNull);
      await MicAccessService().openSettings();
    });
  });
}

/// Plays "Routine", which every test has saved, from its start.
void _playRoutine(TimerHarness h) => expect(
    h.container.read(playlistPlayerProvider.notifier).play(_routine), isTrue);

/// Closes the page and lets the detector let go of the recorder.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump(const Duration(seconds: 1));
}
