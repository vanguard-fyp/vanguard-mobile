import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_semantic_colors.dart';

final lightMode = ThemeData(
  brightness: Brightness.light,
  fontFamily: GoogleFonts.nunito().fontFamily,
  scaffoldBackgroundColor: AppColors.backgroundLight,
  colorScheme: const ColorScheme.light(
    primary: AppColors.primary,
    secondary: AppColors.secondary,
    surface: Colors.white,
    onPrimary: Colors.white,
    onSecondary: AppColors.surfaceDark,
    onSurface: AppColors.surfaceDark,
    primaryContainer: AppColors.trustBlueContainer,
    onPrimaryContainer: AppColors.surfaceDark,
    secondaryContainer: AppColors.trustBlueContainer,
    onSecondaryContainer: AppColors.surfaceDark,
    error: AppColors.criticalBrick,
    onError: Colors.white,
    surfaceContainerHighest: AppColors.surfaceAltLight,
    onSurfaceVariant: AppColors.steelBlue,
    outlineVariant: AppColors.softBlue,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.backgroundLight,
    foregroundColor: AppColors.surfaceDark,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    backgroundColor: Colors.white,
    selectedItemColor: AppColors.primary,
    unselectedItemColor: AppColors.secondary,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
  textTheme: GoogleFonts.nunitoTextTheme(ThemeData.light().textTheme),
  extensions: const [AppSemanticColors.light],
);

final darkMode = ThemeData(
  brightness: Brightness.dark,
  fontFamily: GoogleFonts.nunito().fontFamily,
  scaffoldBackgroundColor: AppColors.backgroundDark,
  colorScheme: ColorScheme.dark(
    primary: AppColors.primary,
    secondary: AppColors.secondary,
    surface: AppColors.surfaceDark,
    onPrimary: AppColors.textDark,
    onSecondary: AppColors.textDark,
    onSurface: AppColors.textDark,
    primaryContainer: AppColors.trustBlueContainerDark,
    onPrimaryContainer: AppColors.textDark,
    secondaryContainer: AppColors.trustBlueContainerDark,
    onSecondaryContainer: AppColors.textDark,
    error: AppColors.errorDark,
    onError: Colors.white,
    surfaceContainerHighest: AppColors.darkOffSurface,
    onSurfaceVariant: AppColors.surfaceLight,
    outlineVariant: AppColors.steelBlue,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.backgroundDark,
    foregroundColor: AppColors.textDark,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    backgroundColor: AppColors.navy,
    selectedItemColor: AppColors.offWhite,
    unselectedItemColor: AppColors.softBlue,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.offWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  ),
  textTheme: GoogleFonts.nunitoTextTheme(ThemeData.dark().textTheme),
  extensions: const [AppSemanticColors.dark],
);
