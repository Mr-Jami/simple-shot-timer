// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/mic_access_provider.dart';
import '../providers/providers.dart';
import 'notice_panel.dart';

/// Says that the microphone is not allowed, for as long as that is so, and
/// leads to the system settings (issues #105, #119).
///
/// Back from the settings with the microphone allowed, it goes by itself.
class MicRefusedPanel extends ConsumerStatefulWidget {
  const MicRefusedPanel({super.key});

  @override
  ConsumerState<MicRefusedPanel> createState() => _MicRefusedPanelState();
}

class _MicRefusedPanelState extends ConsumerState<MicRefusedPanel> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () =>
          unawaited(ref.read(micRefusedProvider.notifier).recheck()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NoticePanel(
      icon: Icons.mic_off,
      text: ref.watch(micRefusedProvider) ? context.tr('mic.refused') : null,
      actionLabel: context.tr('mic.openSettings'),
      // Opening the settings puts nothing right yet, so there is no try for
      // the panel to wait for.
      onAction: () {
        unawaited(ref.read(micAccessServiceProvider).openSettings());
      },
    );
  }
}
