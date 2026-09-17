import 'package:flutter/material.dart';

/// The original Vanguard palette (steelBlue / navy) restored.
///
/// The semantic token names used by the theme and by newer widgets
/// (`AppSemanticColors`, severity helpers) are kept and mapped onto this
/// original palette so nothing built on top of them breaks.
class AppColors {
  AppColors._();

  // ── Original base palette ─────────────────────────────────────────────────
  static const Color deepNavy = Color(0xFF0D1321);
  static const Color navy = Color(0xFF1D2D44);
  static const Color steelBlue = Color(0xFF3E5C76);
  static const Color softBlue = Color(0xFF748CAB);
  static const Color offWhite = Color(0xFFF0EBD8);

  // ── Semantic colors (light-blue accent + lavender surface) ────────────────
  // static const Color primary = skyBlue;
  static const Color primary = Color(0xFF648DE1);
  static const Color secondary = softBlue;

  static const Color backgroundDark = deepNavy;
  static const Color surfaceDark = navy;

  static const Color backgroundLight = lavenderBg;
  static const Color surfaceLight = Color(0xFFFFFFFF);

  static const Color textDark = Colors.white;
  static const Color textLight = deepNavy;

  // Extended tokens consumed by the theme + newer widgets, mapped onto the
  // original palette so the restored look stays consistent everywhere.

  static const Color trustBlue = steelBlue;
  static const Color trustBlueDark = softBlue;
  static const Color trustBlueContainer = Color(0xFFDCE4EE);
  static const Color trustBlueContainerDark = navy;

  static const Color warmWhite = surfaceLight;
  static const Color warmSurface = surfaceLight;
  static const Color warmOffSurface = offWhite;

  static const Color charcoal = deepNavy;
  static const Color darkOffSurface = Color(0xFF24374F);

  static const Color onBrandLight = Colors.white;
  static const Color onBrandDark = Colors.white;
  static const Color onSurfaceLight = deepNavy;
  static const Color onSurfaceDark = Colors.white;

  static const Color urgencyRed = Color(0xFFD32F2F);
  static const Color urgencyRedDark = Color(0xFFEF5350);
  static const Color onUrgencyRed = Colors.white;

  // "Warning"/medium tier — a periwinkle blue (replaces the original amber so
  // the palette stays in the blue family, no yellow).
  static const Color warningAmber = Color(0xFF8E7CE8);
  static const Color warningAmberDark = Color(0xFFA99BF0);
  static const Color onWarning = Colors.white;

  static const Color successGreen = Color(0xFF3E7C63);
  static const Color successGreenDark = Color(0xFF6FB99A);
  static const Color onSuccess = Colors.white;

  // ── Home surface palette (light lavender + light blue) ────────────────────
  static const Color lavenderBg = Color(0xFFEDEEF7);
  static const Color skyBlue = Color(0xFF5B8DEF);
  static const Color skyBlueDark = Color(0xFF7FA9F5);
}
