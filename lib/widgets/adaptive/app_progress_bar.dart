// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme/apple_look.dart';

/// How far something is, from 0 to 1, as a bar. For a wait of unknown length
/// there is `CircularProgressIndicator.adaptive`.
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    if (!context.appleLook) return LinearProgressIndicator(value: value);
    return Semantics(
      value: '${(value * 100).round()}%',
      child: CupertinoLinearActivityIndicator(
        progress: value.clamp(0, 1),
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}
