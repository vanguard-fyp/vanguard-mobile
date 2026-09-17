import 'package:flutter/material.dart';

/// The single source of truth for every colour in the app.
///
/// The original Vanguard palette (steelBlue / navy) plus the home-surface
/// palette (lavender / sky-blue) and the greeting-card brand tones all live
/// here. Semantic tokens ([AppSemanticColors]), severity helpers, the
/// [ThemeData] in `theme.dart`, and the home [HomePalette] all resolve their
/// colours from these constants so there is exactly one place to change a hue.
class AppColors {
  AppColors._();

  // ── Base palette ──────────────────────────────────────────────────────────
  static const Color deepNavy = Color(0xFF0D1321);
  static const Color navy = Color(0xFF1D2D44);
  static const Color steelBlue = Color(0xFF3E5C76);
  static const Color softBlue = Color(0xFF748CAB);
  static const Color offWhite = Color(0xFFF0EBD8);

  // ── Semantic base ─────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF648DE1);
  static const Color secondary = softBlue;

  static const Color backgroundDark = deepNavy;
  static const Color surfaceDark = navy;

  static const Color backgroundLight = lavenderBg;
  static const Color surfaceLight = Color(0xFFFFFFFF);

  static const Color textDark = Colors.white;

  // Container / surface tokens consumed by the theme.
  static const Color trustBlueContainer = Color(0xFFDCE4EE);
  static const Color trustBlueContainerDark = navy;
  static const Color surfaceAltLight = Color(0xFFF4F5FB);
  static const Color darkOffSurface = Color(0xFF24374F);

  // ── Urgency / warning / success ───────────────────────────────────────────
  static const Color urgencyRed = Color(0xFFD32F2F);
  static const Color errorDark = Color(0xFFEF5350);

  // "Warning"/medium tier — a periwinkle blue (keeps the palette in the blue
  // family, no yellow).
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

  // Home text / hairline tones (unique to the home surface).
  static const Color inkSoftLight = Color(0xFF6B7A90);
  static const Color inkSoftDark = Color(0xFF9FB0C8);
  static const Color borderLight = Color(0xFFE1E3F0);
  static const Color borderDark = Color(0x1FFFFFFF);
  static const Color accentSoftLight = Color(0x1A5B8DEF); // ~10% skyBlue
  static const Color accentSoftDark = Color(0x267FA9F5); // ~15% skyBlueDark

  // ── Greeting-card brand tones (calm, grounded navy/cobalt) ────────────────
  static const Color greetingBgLight = Color(0xFF1E3A8A);
  static const Color greetingBgDark = Color(0xFF1E293B);
  static const Color greetingBorderLight = Color(0xFF2563EB);
  static const Color greetingBorderDark = Color(0xFF334155);
  static const Color brandGradientLightEnd = Color(0xFF2563EB);
  static const Color brandGradientDarkEnd = Color(0xFF0F172A);
}
