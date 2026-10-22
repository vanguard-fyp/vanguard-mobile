import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Soft tinted surfaces that give cards a little colour without breaking
/// harmony: every tint sits at the same lightness and low saturation, so
/// they read as one family, and each one carries a meaning.
///
/// * [brand] – identity, people, the app itself (greeting, contacts)
/// * [sos] – emergencies only
/// * [care] – health and medical information
/// * [voice] – speaking and listening (voice messages)
/// * [aid] – help, safety, "I'm safe"
/// * [assist] – the AI assistant
/// * [caution] – guidance and safety tips
///
/// Use [bg] for the card and [ink] for its icon / accent text. In dark mode
/// the tint becomes a low-alpha wash of the ink over the dark surface.
enum AppTone { brand, sos, care, voice, aid, assist, caution }

class AppTint {
  const AppTint(this.bg, this.ink);

  final Color bg;
  final Color ink;

  static const _light = {
    AppTone.brand: AppTint(Color(0xFFE5ECFB), Color(0xFF3F66C2)),
    AppTone.sos: AppTint(AppColors.urgencySurface, AppColors.urgencyRed),
    AppTone.care: AppTint(Color(0xFFE0F2F1), Color(0xFF237F79)),
    AppTone.voice: AppTint(Color(0xFFECE9FB), Color(0xFF5B4FC4)),
    AppTone.aid: AppTint(Color(0xFFE3F2EA), AppColors.successGreen),
    AppTone.assist: AppTint(Color(0xFFE3EFFB), Color(0xFF2F6FB8)),
    AppTone.caution: AppTint(Color(0xFFFBF0DF), Color(0xFF9A5B0C)),
  };

  static AppTint of(BuildContext context, AppTone tone) {
    final light = _light[tone]!;
    if (Theme.of(context).brightness == Brightness.light) return light;
    final ink = Color.lerp(light.ink, Colors.white, 0.35)!;
    return AppTint(ink.withValues(alpha: 0.16), ink);
  }
}
