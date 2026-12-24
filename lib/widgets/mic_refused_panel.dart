// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_localizations.dart';
import '../providers/mic_access_provider.dart';
import '../providers/providers.dart';
import '../utils/motion.dart';

/// Says that the microphone is not allowed, for as long as that is so, and
/// leads to the system settings (issues #105, #119). Takes no room, the gap
/// below it included, while there is nothing to say.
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
    final refused = ref.watch(micRefusedProvider);
    return AnimatedSize(
      duration: motion(context, kMotionMedium),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: refused
          ? const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: _Panel(),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

class _Panel extends ConsumerWidget {
  const _Panel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.mic_off, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  // Read out when it appears: it answers a tap on START.
                  child: Semantics(
                    liveRegion: true,
                    child: Text(context.tr('mic.refused')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton(
                onPressed: () =>
                    ref.read(micAccessServiceProvider).openSettings(),
                child: Text(context.tr('mic.openSettings')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
