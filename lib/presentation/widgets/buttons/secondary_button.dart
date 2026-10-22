import 'package:flutter/material.dart';

class SecondaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool iconBeforeText;
  final double gap;
  final Color? iconColor;
  final double? iconSize;

  const SecondaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.icon,
    this.iconBeforeText = true,
    this.gap = 8.0,
    this.iconColor,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final onPrimaryColor = Theme.of(context).colorScheme.surface;
    final actualIconColor = iconColor ?? onPrimaryColor;

    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 24),
        side: BorderSide(color: primaryColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: primaryColor,
      ),
      onPressed: onPressed,
      child: icon == null
          ? Text(text, style: TextStyle(color: onPrimaryColor))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (iconBeforeText)
                  Icon(icon, color: actualIconColor, size: iconSize),
                if (iconBeforeText) SizedBox(width: gap),
                Text(
                  text,
                  style: TextStyle(color: onPrimaryColor, fontSize: 15),
                ),
                if (!iconBeforeText) SizedBox(width: gap),
                if (!iconBeforeText)
                  Icon(icon, color: actualIconColor, size: iconSize),
              ],
            ),
    );
  }
}
