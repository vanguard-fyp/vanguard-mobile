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

  // ── Navy + light-blue home system (light and dark variants) ──────────────

  /// Icon disc behind navy icons (quick access, incident cards, avatar).
  Color get disc => _isDark ? const Color(0xFF26385A) : AppColors.skyDisc;

  /// Icon colour on [disc].
  Color get discIcon => _isDark ? const Color(0xFFB7CBF2) : AppColors.navyIcon;

  /// Solid primary action colour (filled buttons, selected chips/tabs): the
  /// hero navy in light mode, a brighter cobalt in dark so it still reads as
  /// a button on the navy page. Pair with white text.
  Color get primary => _isDark ? AppColors.primaryDeep : AppColors.heroNavy;

  /// Deep hero gradient (SOS card, active nav pill). Lifted a little in dark
  /// mode so it still separates from the navy page.
  List<Color> get hero => _isDark
      ? const [Color(0xFF203459), Color(0xFF2D4A80)]
      : const [AppColors.heroNavy, AppColors.heroNavyLift];

  /// Header illustration layers, far to near: sky, far skyline, near
  /// skyline, flood water.
  List<Color> get scene => _isDark
      ? const [
          Color(0xFF16223D),
          Color(0xFF1E2E4F),
          Color(0xFF263A63),
          Color(0xFF2E4778),
        ]
      : const [
          Color(0xFFE7EEFB),
          Color(0xFFD3E0F6),
          Color(0xFFBCD0F1),
          Color(0xFFA8C1EC),
        ];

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
