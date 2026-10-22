import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'home_palette.dart';

/// The app palette expressed as a full [ThemeData]: navy primary, light-blue
/// containers, palette page/card surfaces, borderless filled fields and
/// rounded buttons, sheets and dialogs.
///
/// Wrap a page in [PaletteTheme] so every widget that reads the colour scheme
/// (and every sheet or dialog it opens, since modal routes capture the theme
/// they are opened from) matches the rest of the app in light and dark.
ThemeData paletteTheme(BuildContext context) {
  final base = Theme.of(context);
  final palette = HomePalette.of(context);
  final rounded16 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  final buttonText = (base.textTheme.labelLarge ?? const TextStyle()).copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  OutlineInputBorder field(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: side,
  );

  return base.copyWith(
    scaffoldBackgroundColor: palette.background,
    colorScheme: base.colorScheme.copyWith(
      primary: palette.primary,
      onPrimary: Colors.white,
      primaryContainer: palette.disc,
      onPrimaryContainer: palette.discIcon,
      secondary: palette.discIcon,
      secondaryContainer: palette.disc,
      onSecondaryContainer: palette.discIcon,
      surface: palette.surface,
      onSurface: palette.ink,
      onSurfaceVariant: palette.inkSoft,
      surfaceContainerHighest: palette.background,
      surfaceContainerHigh: palette.background,
      surfaceContainer: palette.background,
      surfaceContainerLow: palette.surface,
      outlineVariant: palette.border,
      error: AppColors.criticalBrick,
    ),
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: palette.background,
      foregroundColor: palette.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      // Built on the app text theme so the title keeps the app font.
      titleTextStyle: (base.textTheme.titleLarge ?? const TextStyle()).copyWith(
        color: palette.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: palette.surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: base.dividerTheme.copyWith(color: palette.border),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: palette.surface,
      prefixIconColor: palette.discIcon,
      border: field(BorderSide.none),
      enabledBorder: field(BorderSide.none),
      disabledBorder: field(BorderSide.none),
      focusedBorder: field(BorderSide(color: palette.discIcon, width: 1.5)),
      errorBorder: field(const BorderSide(color: AppColors.criticalBrick)),
      focusedErrorBorder: field(
        const BorderSide(color: AppColors.criticalBrick, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 52),
        shape: rounded16,
        textStyle: buttonText,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: rounded16,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.discIcon,
        side: BorderSide(color: palette.discIcon),
        minimumSize: const Size(0, 52),
        shape: rounded16,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.discIcon),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: palette.background,
      modalBackgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.primary,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
  );
}

/// Applies [paletteTheme] to [child].
class PaletteTheme extends StatelessWidget {
  const PaletteTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: paletteTheme(context), child: child);
}
