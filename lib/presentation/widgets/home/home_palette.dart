import 'package:flutter/material.dart';

/// The disciplined home-screen palette.
///
/// The calm parts of the home surface use at most four colours:
///  * [background] — a soft lavender page backdrop.
///  * [surface] — clean white cards sitting on the lavender.
///  * [accent] — a light blue used for icons, tints and highlights.
///  * [ink] — the primary text colour.
///
/// Red is intentionally NOT part of this palette; it is reserved for the SOS
/// hero and genuine emergencies. Resolve once per build with
/// `HomePalette.of(context)` and reuse across the home widgets so light and
/// dark modes stay consistent.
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

  /// Solid humanoid brand color for greeting card (calm, grounded navy/cobalt).
  Color get greetingCardBg =>
      background == _darkBg ? const Color(0xFF1E293B) : const Color(0xFF1E3A8A);

  /// Secondary tint for the greeting card.
  Color get greetingCardBorder =>
      background == _darkBg ? const Color(0xFF334155) : const Color(0xFF2563EB);

  /// Gradient used for the feature/greeting card (calm, grounded humanoid tones).
  List<Color> get brandGradient => background == _darkBg
      ? const [Color(0xFF1E293B), Color(0xFF0F172A)]
      : const [Color(0xFF1E3A8A), Color(0xFF2563EB)];

  static const _lavender = Color(0xFFEDEEF7);
  static const _skyBlue = Color(0xFF5B8DEF);
  static const _navyInk = Color(0xFF1D2D44);

  static const _darkBg = Color(0xFF0D1321);
  static const _darkSurface = Color(0xFF1D2D44);
  static const _darkSurfaceAlt = Color(0xFF24374F);
  static const _skyBlueDark = Color(0xFF7FA9F5);

  static const light = HomePalette(
    background: _lavender,
    surface: Colors.white,
    surfaceAlt: Color(0xFFF4F5FB),
    accent: _skyBlue,
    accentSoft: Color(0x1A5B8DEF), // ~10% skyBlue
    ink: _navyInk,
    inkSoft: Color(0xFF6B7A90),
    border: Color(0xFFE1E3F0),
  );

  static const dark = HomePalette(
    background: _darkBg,
    surface: _darkSurface,
    surfaceAlt: _darkSurfaceAlt,
    accent: _skyBlueDark,
    accentSoft: Color(0x267FA9F5), // ~15% skyBlueDark
    ink: Colors.white,
    inkSoft: Color(0xFF9FB0C8),
    border: Color(0x1FFFFFFF),
  );

  static HomePalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
