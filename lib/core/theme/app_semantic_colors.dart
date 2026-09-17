import 'package:flutter/material.dart';
import 'app_colors.dart';

/// ThemeExtension providing semantic warning and success colour tokens that
/// are not part of the standard Material [ColorScheme].
///
/// Access via [AppSemanticColors.of(context)].
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.warning,
    required this.onWarning,
    required this.success,
    required this.onSuccess,
  });

  final Color warning;
  final Color onWarning;
  final Color success;
  final Color onSuccess;

  // ── Static instances ───────────────────────────────────────────────────

  static const light = AppSemanticColors(
    warning:   AppColors.warningAmber,
    onWarning: AppColors.onWarning,
    success:   AppColors.successGreen,
    onSuccess: AppColors.onSuccess,
  );

  static const dark = AppSemanticColors(
    warning:   AppColors.warningAmberDark,
    onWarning: AppColors.onWarning,
    success:   AppColors.successGreenDark,
    onSuccess: AppColors.onSuccess,
  );

  // ── Convenience accessor ───────────────────────────────────────────────

  /// Retrieves the [AppSemanticColors] from the current [BuildContext]'s theme.
  static AppSemanticColors of(BuildContext context) =>
      Theme.of(context).extension<AppSemanticColors>()!;

  // ── ThemeExtension overrides ───────────────────────────────────────────

  @override
  AppSemanticColors copyWith({
    Color? warning,
    Color? onWarning,
    Color? success,
    Color? onSuccess,
  }) =>
      AppSemanticColors(
        warning:   warning   ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        success:   success   ?? this.success,
        onSuccess: onSuccess ?? this.onSuccess,
      );

  @override
  AppSemanticColors lerp(AppSemanticColors? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      warning:   Color.lerp(warning,   other.warning,   t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      success:   Color.lerp(success,   other.success,   t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSemanticColors &&
        other.warning   == warning   &&
        other.onWarning == onWarning &&
        other.success   == success   &&
        other.onSuccess == onSuccess;
  }

  @override
  int get hashCode => Object.hash(warning, onWarning, success, onSuccess);
}
