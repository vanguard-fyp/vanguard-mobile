import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// One hazard type in the "What is happening?" grid of the report sheet.
class HazardTypeTile extends StatelessWidget {
  const HazardTypeTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  static const _padV = 10.0, _disc = 34.0, _gap = 6.0, _fontSize = 12.0;

  /// Tile height that fits the icon and one line of label at the user's
  /// font size (line height ~1.35 of the scaled font, plus a little slack).
  static double heightFor(TextScaler scaler) =>
      _padV * 2 + _disc + _gap + scaler.scale(_fontSize) * 1.35 + 2;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: selected ? palette.primary : palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: _padV),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: _disc,
                height: _disc,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: selected ? Colors.white : palette.discIcon,
                ),
              ),
              const SizedBox(height: _gap),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: _fontSize,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
