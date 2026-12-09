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
  // Deeper shade of [primary] for filled brand surfaces with white text
  // (4.6:1), e.g. the home greeting card. Same hue as buttons and nav.
  static const Color primaryDeep = Color(0xFF4F74C8);

  // ── Home: navy + light-blue system ─────────────────────────────────────────
  // Deep navy hero (with a subtle diagonal lift), light-blue panels and icon
  // discs, all one blue family so sections connect from deep to shallow.
  static const Color heroNavy = Color(0xFF16284A);
  static const Color heroNavyLift = Color(0xFF26437A);
  static const Color skyPanelTop = Color(0xFFEEF3FC);
  static const Color skyPanelBottom = Color(0xFFDCE6F8);
  static const Color skyDisc = Color(0xFFE5EDFA); // icon discs on white
  static const Color navyIcon = Color(0xFF2B4A85); // icons on light blue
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
  // Vivid red is reserved for SOS / emergency actions only, so it stays the
  // single thing on screen that shouts.
  static const Color urgencyRed = Color(0xFFD32F2F);
  static const Color urgencyRedLight = Color(0xFFE5484D); // SOS gradient start
  static const Color urgencyRedDeep = Color(0xFFB42323); // SOS text on tint
  static const Color urgencySurface = Color(0xFFFDEDED); // SOS tint surface
  static const Color urgencyBorder = Color(0xFFF7D4D4); // SOS hairline
  // Blood type printed in red on the navy Medical ID card. The urgency reds
  // above only reach ~3:1 on heroNavy; this lighter red reaches ~5.8:1.
  static const Color bloodTypeOnNavy = Color(0xFFFF7A7A);

  // Critical incidents, errors and validation: a calm brick red. Lower chroma
  // than the SOS red, so the incident feed reads as serious without glare and
  // never competes with SOS. 5.3:1 on white; the dark variant is 5.4:1 on navy.
  static const Color criticalBrick = Color(0xFFB5473F);
  static const Color errorDark = Color(0xFFE8857C);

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

  // ── Emergency / danger surface (reserved red — used sparingly) ────────────
  static const Color dangerStrong = Color(0xFFDC2626); // red-600
  static const Color dangerText = Color(0xFFB91C1C); // red-700

  // Caution / "Alert" tier (amber) — softer than danger red.
  static const Color cautionAmber = Color(0xFFF59E0B); // amber-500
  static const Color dangerSurfaceLight = Color(0xFFFEE2E2); // red-100
  static const Color dangerBorderLight = Color(0xFFFECACA); // red-200

  // ── Hazard accent palette (icon + tint pairs per disaster type) ───────────
  static const Color hazardFloodIcon = Color(0xFF0369A1); // sky-700
  static const Color hazardFloodBg = Color(0xFFE0F2FE); // sky-100
  static const Color hazardQuakeIcon = Color(0xFFB45309); // amber-700
  static const Color hazardQuakeBg = Color(0xFFFEF3C7); // amber-100
  static const Color hazardTsunamiIcon = Color(0xFF0891B2); // cyan-600
  static const Color hazardTsunamiBg = Color(0xFFCFFAFE); // cyan-100
  static const Color hazardFireIcon = Color(0xFFDC2626); // red-600
  static const Color hazardFireBg = Color(0xFFFEE2E2); // red-100
  static const Color hazardVolcanoIcon = Color(0xFFEA580C); // orange-600
  static const Color hazardVolcanoBg = Color(0xFFFFEDD5); // orange-100
  static const Color hazardWindIcon = Color(0xFF4F46E5); // indigo-600
  static const Color hazardWindBg = Color(0xFFE0E7FF); // indigo-100

  // Haze (warm brown/amber smoke tone)
  static const Color hazardHazeIcon = Color(0xFF92400E); // amber-800
  static const Color hazardHazeBg = Color(0xFFFEF3C7); // amber-100

  // Landslide (earthy olive/brown)
  static const Color hazardLandslideIcon = Color(0xFF78350F); // amber-900
  static const Color hazardLandslideBg = Color(0xFFFFF7ED); // orange-50

  // Lightning / Thunderstorm (vivid yellow-gold)
  static const Color hazardLightningIcon = Color(0xFFD97706); // amber-600
  static const Color hazardLightningBg = Color(0xFFFFFBEB); // amber-50
}
