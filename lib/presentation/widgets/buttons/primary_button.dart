import 'package:flutter/material.dart';

class PrimaryButton extends StatelessWidget {
  final String btnText;
  final VoidCallback? onPressed;
  final bool isLoading;
  final double? width;
  final EdgeInsets? padding;
  final double? elevation;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? fontSize;
  final TextStyle? textStyle;

  const PrimaryButton({
    super.key,
    required this.btnText,
    required this.onPressed,
    required this.isLoading,
    this.width,
    this.padding,
    this.elevation,
    this.backgroundColor,
    this.foregroundColor,
    this.fontSize = 16,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isLoading ? 0.8 : 1.0,
      child: SizedBox(
        width: width ?? double.infinity, //full-wdith button/ normal defined
        child: ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            padding: padding ?? const EdgeInsets.symmetric(vertical: 16),
            elevation: elevation,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            backgroundColor:
                backgroundColor ?? Theme.of(context).colorScheme.primary,
            foregroundColor:
                foregroundColor ?? Theme.of(context).colorScheme.onPrimary,
          ),
          child: isLoading
              ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      foregroundColor ??
                          Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                )
              : Text(
                  btnText,
                  style:
                      textStyle ??
                      TextStyle(
                        fontSize: fontSize,
                        fontWeight: FontWeight.bold,
                      ),
                ),
        ),
      ),
    );
  }
}
