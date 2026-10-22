import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The single standardized text input for the app (auth, forms, etc.).
///
/// Clean, professional styling driven entirely by the active [ColorScheme]:
///  * a soft filled surface that lifts to full surface on focus,
///  * a hairline resting border that thickens into the primary colour on focus,
///  * calm, consistent label / hint / icon tones,
///  * a built-in show/hide toggle for obscured fields.
///
/// Never pass hard-coded colours here — everything resolves from the theme so
/// light and dark stay consistent.
class CustomInputField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final bool obscureText;
  final String? Function(String?)? validator;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final String? hintText;
  final EdgeInsets? contentPadding;
  final bool? enabled;
  final Color? fillColor;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;

  /// Keyboard action key (e.g. next / done) and what it does.
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  /// Lets the OS fill saved emails / passwords / phone numbers.
  final Iterable<String>? autofillHints;

  const CustomInputField({
    super.key,
    required this.label,
    required this.controller,
    required this.obscureText,
    this.validator,
    this.prefixIcon,
    this.keyboardType,
    this.hintText,
    this.contentPadding,
    this.enabled,
    this.fillColor,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.onFieldSubmitted,
    this.autofillHints,
  });

  @override
  State<CustomInputField> createState() => _CustomInputFieldState();
}

class _CustomInputFieldState extends State<CustomInputField> {
  late bool _isObscured;
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _isObscured = widget.obscureText;
    _focusNode.addListener(() {
      if (_focused != _focusNode.hasFocus) {
        setState(() => _focused = _focusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  static const _radius = 14.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = widget.enabled ?? true;

    // Resting fill sits just above the surface; on focus it lifts to the clean
    // surface so the field reads as "active".
    final restingFill =
        widget.fillColor ?? cs.surfaceContainerHighest.withValues(alpha: 0.6);
    final fill = _focused ? cs.surface : restingFill;

    final hairline = cs.outlineVariant.withValues(alpha: 0.6);
    final iconColor = _focused ? cs.primary : cs.onSurfaceVariant;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(_radius),
      borderSide: BorderSide(color: color, width: width),
    );

    return TextFormField(
      controller: widget.controller,
      focusNode: _focusNode,
      obscureText: widget.obscureText && _isObscured,
      keyboardType: widget.keyboardType,
      validator: widget.validator,
      enabled: enabled,
      inputFormatters: widget.inputFormatters,
      textCapitalization: widget.textCapitalization,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      autofillHints: widget.autofillHints,
      cursorColor: cs.primary,
      style: TextStyle(
        color: cs.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: widget.label,
        labelStyle: TextStyle(
          color: _focused ? cs.primary : cs.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        floatingLabelStyle: TextStyle(
          color: cs.primary,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
        hintText: widget.hintText,
        hintStyle: TextStyle(
          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
          fontSize: 14,
        ),
        filled: true,
        fillColor: fill,
        isDense: true,
        contentPadding:
            widget.contentPadding ??
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        prefixIcon: widget.prefixIcon != null
            ? Icon(widget.prefixIcon, size: 20, color: iconColor)
            : null,
        prefixIconConstraints: const BoxConstraints(minWidth: 44),
        suffixIcon: widget.obscureText
            ? IconButton(
                splashRadius: 20,
                icon: Icon(
                  _isObscured
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
                onPressed: () => setState(() => _isObscured = !_isObscured),
              )
            : null,
        border: border(hairline, 1),
        enabledBorder: border(hairline, 1),
        focusedBorder: border(cs.primary, 1.8),
        errorBorder: border(cs.error, 1.2),
        focusedErrorBorder: border(cs.error, 1.8),
        disabledBorder: border(hairline.withValues(alpha: 0.4), 1),
        errorStyle: TextStyle(
          color: cs.error,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
