// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'apple_look.dart';

/// As far from black as from white, about 4.5:1 to either. So it keeps 3:1
/// to the ink and to every surface, in each of the themes.
const kMiddleGrey = Color(0xFF767676);

/// Builds the app's [ThemeData] for one brightness.
///
/// The palette is true monochrome: a pure black/white headline pair, neutral
/// grey container variants and no hue anywhere except the functional error
/// red. Every Material colour role a stock widget can pick up is overridden
/// in [monochromeScheme]; `test/theme_monochrome_test.dart` guards that no
/// seed hue leaks back in.
///
/// [platform] is the one the app runs on; tests and previews name another.
/// On iPhone the theme also gives sliders, switches, buttons and app bars
/// their iOS look (issue #124), so that the plain Flutter widget is right on
/// both. What a theme can't change has a control in `lib/widgets/adaptive/`.
ThemeData buildAppTheme(
  Brightness brightness, {
  required bool highContrast,
  TargetPlatform? platform,
}) {
  final theme = _baseTheme(
    brightness,
    highContrast: highContrast,
    platform: platform ?? defaultTargetPlatform,
  );
  return drawsAppleControls(theme.platform) ? _withAppleLook(theme) : theme;
}

ThemeData _baseTheme(
  Brightness brightness, {
  required bool highContrast,
  required TargetPlatform platform,
}) {
  final scheme = monochromeScheme(brightness, highContrast: highContrast);
  return ThemeData(
    platform: platform,
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    // Kill the M3 surface-tint bloom globally so elevated surfaces (dialogs,
    // bottom sheets, menus) stay neutral grey instead of picking up a hue.
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surfaceContainer,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: scheme.outline,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      // A visible edge so menus read as a surface on a black background.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: scheme.outline),
      ),
    ),
    cardTheme: const CardThemeData(surfaceTintColor: Colors.transparent),
    // Selected choice chips invert (ink pill, paper label), the same
    // treatment the START button uses, instead of M3's tinted container.
    chipTheme: ChipThemeData(
      selectedColor: scheme.onSurface,
      checkmarkColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              // A chip that can't be picked keeps a faint edge: the outline
              // is for the ones that can.
              : states.contains(WidgetState.disabled)
                  ? scheme.outlineVariant
                  : scheme.outline,
          width: highContrast ? 2 : 1,
        ),
      ),
      labelStyle: TextStyle(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.surface
              : scheme.onSurface,
        ),
      ),
    ),
    // The selected segment inverts too. M3 fills it with the container grey,
    // which can't be told from the sheet around it (issue #121).
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: scheme.onSurface,
        selectedForegroundColor: scheme.surface,
      ),
    ),
    // A switch that is off has the grey of secondary text for its thumb. M3
    // gives it the outline's, which on the track looks like a switch that
    // can't be used (issue #129). Null leaves the other states to M3.
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ||
                states.contains(WidgetState.disabled)
            ? null
            : scheme.onSurfaceVariant,
      ),
    ),
    // The part of a slider that is not filled. M3 gives it the container
    // grey, which can't be told from the sheet of Timer setup, and hardly
    // from a page. The outline won't do either: in high contrast it is the
    // ink of the filled part.
    sliderTheme: SliderThemeData(
      inactiveTrackColor: kMiddleGrey,
      inactiveTickMarkColor: scheme.surface,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    // Bottom tabs: the selected icon sits in an inverted pill, the same
    // treatment as a selected chip and the START button.
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.onSurface,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.surface
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    textTheme: const TextTheme().apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
  );
}

/// [theme] with the look of iOS, in the app's own colours.
ThemeData _withAppleLook(ThemeData theme) {
  final scheme = theme.colorScheme;
  // A button fades under the finger. Nothing spreads from it.
  final fading = ButtonStyle(
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    foregroundBuilder: (_, states, child) => AnimatedOpacity(
      opacity: states.contains(WidgetState.pressed) ? 0.4 : 1,
      duration: const Duration(milliseconds: 100),
      child: child,
    ),
  );
  return theme.copyWith(
    // A row that is held turns grey at once, as an iOS list does it.
    splashFactory: NoSplash.splashFactory,
    textButtonTheme: TextButtonThemeData(style: fading),
    outlinedButtonTheme: OutlinedButtonThemeData(style: fading),
    iconButtonTheme: IconButtonThemeData(style: fading),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? scheme.surface.withValues(alpha: 0.35)
              : Colors.transparent,
        ),
      ),
    ),
    appBarTheme: theme.appBarTheme.copyWith(
      centerTitle: true,
      toolbarHeight: 44,
      titleTextStyle: theme.textTheme.titleMedium!.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: scheme.onSurface,
      ),
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
    ),
    // Drawn here and not by Slider.adaptive: the unfilled part of Flutter's
    // iOS slider has a grey of its own that can hardly be told from a page
    // (issue #129), and nothing can change it.
    sliderTheme: theme.sliderTheme.copyWith(
      trackHeight: 4,
      trackShape: const _EvenTrackShape(),
      tickMarkShape: SliderTickMarkShape.noTickMark,
      thumbColor: Colors.white,
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 14,
        elevation: 3,
        pressedElevation: 3,
      ),
      // Not seen, but it is what a finger can take hold of.
      overlayColor: Colors.transparent,
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
      // The thumb has to be dragged: a tap beside it, or a scroll that
      // begins on the slider, changes nothing.
      allowedInteraction: SliderInteraction.slideThumb,
    ),
    adaptations: const [_AppleSwitch()],
  );
}

/// The colours of `Switch.adaptive` on iPhone, which has none of the theme's
/// by itself and is green when on. On is ink. Off is [kMiddleGrey], like the
/// unfilled part of a slider: the grey of iOS can hardly be seen on a page
/// (issue #129).
class _AppleSwitch extends Adaptation<SwitchThemeData> {
  const _AppleSwitch();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) {
    if (!drawsAppleControls(theme.platform)) return defaultValue;
    final scheme = theme.colorScheme;
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.surface
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onSurface
            : kMiddleGrey,
      ),
    );
  }
}

/// A slider's track with both parts equally high. Material makes the filled
/// one 2 higher.
class _EvenTrackShape extends RoundedRectSliderTrackShape {
  const _EvenTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) =>
      super.paint(
        context,
        offset,
        parentBox: parentBox,
        sliderTheme: sliderTheme,
        enableAnimation: enableAnimation,
        textDirection: textDirection,
        thumbCenter: thumbCenter,
        secondaryOffset: secondaryOffset,
        isDiscrete: isDiscrete,
        isEnabled: isEnabled,
        additionalActiveTrackHeight: 0,
      );
}

/// True-monochrome [ColorScheme]. Every role is a grey (saturation 0) except
/// the error roles, which keep their conventional red.
///
/// [highContrast] removes the grey-on-black secondary text, turns outlines
/// pure white/black and lifts the container fills so tiles and chips still
/// separate from the background at maximum contrast.
///
/// The outline is the only edge many controls have, so it keeps a contrast of
/// 3:1 (WCAG 1.4.11) to every surface, the containers included (issue #129).
/// `outlineVariant` is for what may stay faint: dividers, and controls that
/// can't be used.
ColorScheme monochromeScheme(
  Brightness brightness, {
  required bool highContrast,
}) {
  // Use a neutral grey seed so any role we do not list stays greyscale
  // rather than picking up Material's default purple-tinted defaults.
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF888888),
    brightness: brightness,
    contrastLevel: highContrast ? 1.0 : 0.0,
  );
  if (brightness == Brightness.dark) {
    const white = Colors.white;
    const black = Colors.black;
    final container =
        highContrast ? const Color(0xFF262626) : const Color(0xFF1C1C1C);
    return base.copyWith(
      primary: white,
      onPrimary: black,
      primaryContainer: container,
      onPrimaryContainer: white,
      primaryFixed: container,
      primaryFixedDim: container,
      onPrimaryFixed: white,
      onPrimaryFixedVariant: white,
      secondary: white,
      onSecondary: black,
      secondaryContainer: container,
      onSecondaryContainer: white,
      secondaryFixed: container,
      secondaryFixedDim: container,
      onSecondaryFixed: white,
      onSecondaryFixedVariant: white,
      tertiary: white,
      onTertiary: black,
      tertiaryContainer: container,
      onTertiaryContainer: white,
      tertiaryFixed: container,
      tertiaryFixedDim: container,
      onTertiaryFixed: white,
      onTertiaryFixedVariant: white,
      surface: black,
      onSurface: white,
      onSurfaceVariant: highContrast ? white : const Color(0xFFAAAAAA),
      outline: highContrast ? white : const Color(0xFF6B6B6B),
      outlineVariant:
          highContrast ? const Color(0xFFBBBBBB) : const Color(0xFF222222),
      surfaceDim: black,
      surfaceBright: container,
      surfaceContainerLowest: black,
      surfaceContainerLow:
          highContrast ? const Color(0xFF101010) : const Color(0xFF0A0A0A),
      surfaceContainer:
          highContrast ? const Color(0xFF1A1A1A) : const Color(0xFF111111),
      surfaceContainerHigh:
          highContrast ? const Color(0xFF202020) : const Color(0xFF161616),
      surfaceContainerHighest: container,
      inverseSurface: white,
      onInverseSurface: black,
      inversePrimary: const Color(0xFF333333),
      surfaceTint: Colors.transparent,
      shadow: black,
      scrim: black,
      // Keep error red — functional/safety convention worth more than the
      // mono purity we'd gain by neutralizing it.
      error: const Color(0xFFFF5252),
      onError: black,
      errorContainer: const Color(0xFF3A0F0F),
      onErrorContainer: const Color(0xFFFFB4AB),
    );
  } else {
    const white = Colors.white;
    const black = Colors.black;
    final container =
        highContrast ? const Color(0xFFDDDDDD) : const Color(0xFFE8E8E8);
    return base.copyWith(
      primary: black,
      onPrimary: white,
      primaryContainer: container,
      onPrimaryContainer: black,
      primaryFixed: container,
      primaryFixedDim: container,
      onPrimaryFixed: black,
      onPrimaryFixedVariant: black,
      secondary: black,
      onSecondary: white,
      secondaryContainer: container,
      onSecondaryContainer: black,
      secondaryFixed: container,
      secondaryFixedDim: container,
      onSecondaryFixed: black,
      onSecondaryFixedVariant: black,
      tertiary: black,
      onTertiary: white,
      tertiaryContainer: container,
      onTertiaryContainer: black,
      tertiaryFixed: container,
      tertiaryFixedDim: container,
      onTertiaryFixed: black,
      onTertiaryFixedVariant: black,
      surface: white,
      onSurface: black,
      onSurfaceVariant: highContrast ? black : const Color(0xFF555555),
      outline: highContrast ? black : const Color(0xFF848484),
      outlineVariant:
          highContrast ? const Color(0xFF666666) : const Color(0xFFE5E5E5),
      surfaceDim: container,
      surfaceBright: white,
      surfaceContainerLowest: white,
      surfaceContainerLow:
          highContrast ? const Color(0xFFF4F4F4) : const Color(0xFFF8F8F8),
      surfaceContainer:
          highContrast ? const Color(0xFFEDEDED) : const Color(0xFFF3F3F3),
      surfaceContainerHigh:
          highContrast ? const Color(0xFFE4E4E4) : const Color(0xFFEEEEEE),
      surfaceContainerHighest: container,
      inverseSurface: black,
      onInverseSurface: white,
      inversePrimary: const Color(0xFFCCCCCC),
      surfaceTint: Colors.transparent,
      shadow: black,
      scrim: black,
      error: const Color(0xFFD32F2F),
      onError: white,
      errorContainer: const Color(0xFFFFDAD6),
      onErrorContainer: const Color(0xFF410002),
    );
  }
}
