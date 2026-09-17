import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The disciplined home-screen palette — a semantic view over [AppColors].
///
/// [AppColors] holds every raw colour value (the single source of truth);
/// this class simply groups the home-surface subset into named roles.
///
/// The calm parts of the home surface use at most four colours:
///  * [background] — a soft lavender page backdrop.
///  * [surface] — clean white cards sitting on the lavender.
///  * [accent] — a light blue used for icons, tints and highlights.
///  * [ink] — the primary text colour.
///
/// Red is intentionally NOT part of this palette; it is reserved for the SOS
/// hero and genuine emergencies. Every colour resolves from [AppColors] — the
/// single source of truth — so there are no duplicated hex literals. Resolve
/// once per build with `HomePalette.of(context)` and reuse across the home
/// widgets so light and dark modes stay consistent.
class HomePalette {
  const HomePalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.inkSoft,
    required this.border,
  });

  /// Page backdrop.
  final Color background;

  /// Card / tile background.
  final Color surface;

  /// Slightly recessed surface (e.g. chips, nested tiles).
  final Color surfaceAlt;

  /// Primary accent (light blue).
  final Color accent;

  /// Accent at low opacity, for icon backgrounds and tints.
  final Color accentSoft;

  /// Primary text colour.
  final Color ink;

  /// Secondary / muted text colour.
  final Color inkSoft;

  /// Hairline border colour.
  final Color border;

  bool get _isDark => background == AppColors.backgroundDark;

  /// Solid brand color for greeting card (calm, grounded navy/cobalt).
  Color get greetingCardBg =>
      _isDark ? AppColors.greetingBgDark : AppColors.greetingBgLight;

  /// Secondary tint for the greeting card.
  Color get greetingCardBorder =>
      _isDark ? AppColors.greetingBorderDark : AppColors.greetingBorderLight;

  /// Gradient used for the feature/greeting card.
  List<Color> get brandGradient => _isDark
      ? const [AppColors.greetingBgDark, AppColors.brandGradientDarkEnd]
      : const [AppColors.greetingBgLight, AppColors.brandGradientLightEnd];

  static const light = HomePalette(
    background: AppColors.lavenderBg,
    surface: AppColors.surfaceLight,
    surfaceAlt: AppColors.surfaceAltLight,
    accent: AppColors.skyBlue,
    accentSoft: AppColors.accentSoftLight,
    ink: AppColors.navy,
    inkSoft: AppColors.inkSoftLight,
    border: AppColors.borderLight,
  );

  static const dark = HomePalette(
    background: AppColors.backgroundDark,
    surface: AppColors.surfaceDark,
    surfaceAlt: AppColors.darkOffSurface,
    accent: AppColors.skyBlueDark,
    accentSoft: AppColors.accentSoftDark,
    ink: AppColors.textDark,
    inkSoft: AppColors.inkSoftDark,
    border: AppColors.borderDark,
  );

  static HomePalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
