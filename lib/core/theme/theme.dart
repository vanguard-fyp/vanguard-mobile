import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

final lightMode = ThemeData(
  brightness: Brightness.light,

  fontFamily: GoogleFonts.lato().fontFamily,

  scaffoldBackgroundColor: Colors.white,

  colorScheme: const ColorScheme.light(
    primary: AppColors.primary,
    secondary: AppColors.secondary,
    surface: Colors.white,
    onPrimary: Colors.white,
    onSecondary: AppColors.surfaceDark,
    onSurface: AppColors.surfaceDark,
    error: Colors.red,
    onError: Colors.white,
    surfaceContainerHighest: AppColors.offWhite,
    onSurfaceVariant: AppColors.steelBlue
  ),

  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: AppColors.surfaceDark,
  ),

  bottomNavigationBarTheme: BottomNavigationBarThemeData(
    backgroundColor: AppColors.offWhite,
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
  textTheme: GoogleFonts.latoTextTheme(ThemeData.light().textTheme),
);


final darkMode = ThemeData(
  brightness: Brightness.dark,
  
  fontFamily: GoogleFonts.lato().fontFamily,

  scaffoldBackgroundColor: AppColors.backgroundDark,

  colorScheme: ColorScheme.dark(
    primary: AppColors.primary,
    secondary: AppColors.secondary,
    surface: AppColors.surfaceDark,
    onPrimary: AppColors.textDark,
    onSecondary: AppColors.textDark,
    onSurface: AppColors.textDark,
    error: Colors.red.shade400,
    onError: Colors.white,
    surfaceContainerHighest: AppColors.primary,
    onSurfaceVariant: AppColors.surfaceLight
  ),

  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.backgroundDark,
    foregroundColor: AppColors.textDark,
  ),

  bottomNavigationBarTheme: BottomNavigationBarThemeData(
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

  textTheme: GoogleFonts.latoTextTheme(ThemeData.dark().textTheme),
);
