import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Profile form field with an obvious editable / read-only difference:
///
/// * editable – white with a visible outline and a small pencil, so it reads
///   as "you can type here";
/// * read-only – a deeper, flat grey-blue fill, muted text and a lock icon.
class ProfileTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool enabled;
  final String? helperText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  const ProfileTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.enabled = true,
    this.helperText,
    this.validator,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final readOnlyFill = Color.lerp(palette.background, palette.inkSoft, 0.12)!;
    final outline = palette.discIcon.withValues(alpha: 0.3);
    OutlineInputBorder border(BorderSide side) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: side,
    );

    final field = TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      enabled: enabled,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: enabled ? palette.ink : palette.inkSoft,
      ),
      decoration: InputDecoration(
        // Read-only fields show their label above the box instead (a
        // floating label would sit awkwardly on the filled edge).
        labelText: enabled ? label : null,
        labelStyle: TextStyle(color: palette.inkSoft),
        floatingLabelStyle: TextStyle(
          color: enabled ? palette.discIcon : palette.inkSoft,
          fontWeight: FontWeight.w700,
        ),
        helperText: helperText,
        helperStyle: TextStyle(color: palette.inkSoft),
        prefixIcon: Icon(
          icon,
          color: enabled ? palette.discIcon : palette.inkSoft,
        ),
        filled: true,
        fillColor: enabled ? palette.surface : readOnlyFill,
        border: border(BorderSide(color: outline, width: 1.2)),
        enabledBorder: border(BorderSide(color: outline, width: 1.2)),
        disabledBorder: border(BorderSide.none),
        focusedBorder: border(BorderSide(color: palette.discIcon, width: 1.6)),
      ),
      validator: validator,
      onChanged: onChanged,
    );
    if (enabled) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.inkSoft,
            ),
          ),
        ),
        field,
      ],
    );
  }
}
