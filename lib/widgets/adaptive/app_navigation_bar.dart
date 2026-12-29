// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../i18n/app_localizations.dart';
import '../../theme/apple_look.dart';

/// The largest font size, at most [style]'s, at which each of [labels]
/// fits on one line [width] wide at [scaler].
double fittedLabelSize(
  Iterable<String> labels,
  TextStyle style,
  double width,
  TextScaler scaler,
) {
  const step = 0.5;
  const smallest = 6.0;
  bool fits(double size) => labels.every((label) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: style.copyWith(fontSize: size)),
          textScaler: scaler,
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final ok = painter.width <= width;
        painter.dispose();
        return ok;
      });
  var size = style.fontSize ?? 12;
  while (size > smallest && !fits(size)) {
    size -= step;
  }
  return size;
}

/// A tab's label, its icon and its icon while it is selected.
typedef _Tab = (String, IconData, IconData);

/// The bottom tabs: Timer, Drills, Video (unless [showVideo] is off),
/// History, Settings. Five translated labels don't all fit a phone at the
/// theme's size, so they shrink together, just enough for the longest to
/// fit its tab on one line at the user's text size (which the bar caps at
/// 1.3x).
///
/// On iPhone it is an iOS tab bar: lower, with smaller labels, and the
/// selected tab in ink instead of in a pill.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.showVideo = true,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool showVideo;

  /// Room left and right of a label inside its tab.
  static const double _labelInset = 4;

  /// The largest text the bar has room for, as in Flutter's Material bar.
  static const double _maxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (context.tr('nav.timer'), Icons.timer_outlined, Icons.timer),
      (context.tr('nav.drills'), Icons.bookmarks_outlined, Icons.bookmarks),
      if (showVideo)
        (context.tr('nav.video'), Icons.videocam_outlined, Icons.videocam),
      (context.tr('nav.history'), Icons.history, Icons.history),
      (context.tr('nav.settings'), Icons.settings_outlined, Icons.settings),
    ];
    return context.appleLook ? _apple(context, tabs) : _material(context, tabs);
  }

  /// The size at which every label fits its tab, [style] being the one of
  /// the widest state.
  double _labelSize(
    BuildContext context,
    BoxConstraints box,
    List<_Tab> tabs,
    TextStyle style,
  ) {
    final tab =
        (box.maxWidth - MediaQuery.paddingOf(context).horizontal) / tabs.length;
    return fittedLabelSize(
      [for (final (label, _, _) in tabs) label],
      style,
      tab - 2 * _labelInset,
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _maxTextScale),
    );
  }

  Widget _apple(BuildContext context, List<_Tab> tabs) {
    final scheme = Theme.of(context).colorScheme;
    final cupertino = CupertinoTheme.of(context);
    final style = cupertino.textTheme.tabLabelTextStyle;
    // In high contrast secondary text is ink too, and then nothing would tell
    // which tab is selected: there is no pill, and History has one icon only.
    final inactive = scheme.onSurfaceVariant == scheme.onSurface
        ? scheme.outlineVariant
        : scheme.onSurfaceVariant;
    return LayoutBuilder(
      builder: (context, box) => CupertinoTheme(
        data: cupertino.copyWith(
          textTheme: cupertino.textTheme.copyWith(
            tabLabelTextStyle: style.copyWith(
              fontSize: _labelSize(context, box, tabs, style),
            ),
          ),
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _maxTextScale,
          child: CupertinoTabBar(
            currentIndex: selectedIndex,
            onTap: onDestinationSelected,
            iconSize: 26,
            backgroundColor: scheme.surfaceContainer,
            activeColor: scheme.onSurface,
            inactiveColor: inactive,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
            items: [
              for (final (label, icon, selectedIcon) in tabs)
                BottomNavigationBarItem(
                  icon: Icon(icon),
                  activeIcon: Icon(selectedIcon),
                  label: label,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _material(BuildContext context, List<_Tab> tabs) {
    final theme = Theme.of(context);
    final barTheme = NavigationBarTheme.of(context);
    final base = barTheme.labelTextStyle;
    // Measured bold (the selected label), in the font the bar's Material
    // gives its text.
    final measured = theme.textTheme.bodyMedium!
        .merge(base?.resolve({WidgetState.selected}));
    return LayoutBuilder(builder: (context, box) {
      final size = _labelSize(context, box, tabs, measured);
      return NavigationBarTheme(
        data: barTheme.copyWith(
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => base?.resolve(states)?.copyWith(fontSize: size),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          destinations: [
            for (final (label, icon, selectedIcon) in tabs)
              NavigationDestination(
                icon: Icon(icon),
                selectedIcon: Icon(selectedIcon),
                label: label,
              ),
          ],
        ),
      );
    });
  }
}
