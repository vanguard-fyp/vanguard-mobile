import 'package:flutter/material.dart';

void showCustomSnackbar(
  BuildContext context,
  String message, {
  bool isError = false,
  Color? backgroundColor,
  Color? defaultSuccessColor,
  Color? defaultErrorColor,
}) {
  final Color effectiveColor;
  final theme = Theme.of(context).colorScheme;

  if (backgroundColor != null) {
    effectiveColor = backgroundColor;
  } else if (isError) {
    effectiveColor = defaultErrorColor ?? theme.error;
  } else {
    effectiveColor = defaultSuccessColor ?? theme.primary;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: TextStyle(
          color: effectiveColor.computeLuminance() > 0.5
              ? Colors.black
              : Colors.white,
        ),
      ),
      backgroundColor: effectiveColor,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
    ),
  );
}
