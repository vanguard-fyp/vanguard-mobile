import 'package:flutter/material.dart';

class CustomInputField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final bool obscureText;
  final String? Function(String?)? validator;
  // final String? errorText;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final String? hintText;
  final EdgeInsets? contentPadding;
  final bool? enabled;
  final Color? fillColor;

  const CustomInputField({
    super.key,
    required this.label,
    required this.controller,
    required this.obscureText,
    this.validator,
    // this.errorText,
    this.prefixIcon,
    this.keyboardType,
    this.hintText,
    this.contentPadding,
    this.enabled,
    this.fillColor,
  });

  @override
  State<CustomInputField> createState() => _CustomInputFieldState();
}

class _CustomInputFieldState extends State<CustomInputField> {
  bool _isObscured = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.obscureText && _isObscured,
      keyboardType: widget.keyboardType,
      validator: widget.validator,
      enabled: widget.enabled ?? true,
      decoration: InputDecoration(
        labelText: widget.label,
        // labelStyle: TextStyle(color: theme.secondary),
        hintText: widget.hintText,
        filled: true,
        fillColor: widget.fillColor,
        errorStyle: TextStyle(color: theme.error),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        // errorText: widget.errorText,
        prefixIcon: widget.prefixIcon != null ? Icon(widget.prefixIcon) : null,
        suffixIcon: widget.obscureText
            ? IconButton(
                icon: Icon(
                  _isObscured ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () {
                  setState(() {
                    _isObscured = !_isObscured;
                  });
                },
              )
            : null,

        contentPadding: widget.contentPadding,

        // Border when focused
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: theme.secondary, width: 2),
        ),
      ),
      style: TextStyle(color: theme.onSecondary),
    );
  }
}
