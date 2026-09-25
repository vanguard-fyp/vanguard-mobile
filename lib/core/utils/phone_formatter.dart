import 'package:flutter/services.dart';

/// Shared Malaysian phone-number helpers for the mobile app.
///
/// Mirrors the web `PhoneInput` behaviour: strips non-digits, normalises the
/// country code, and auto-spaces to `+60 1X-XXX XXXX` (mobile) or
/// `+60 X-XXX XXXX` (landline) as the user types. Reuse [MalaysianPhoneFormatter]
/// on any phone `TextField`/`TextFormField` and [isValidMalaysianPhone] for
/// validation.

/// Formats raw input into a canonical spaced Malaysian number.
String formatMalaysianPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  // Normalise leading country code / trunk zero into the local subscriber part.
  String local;
  if (digits.startsWith('60')) {
    local = digits.substring(2);
  } else if (digits.startsWith('0')) {
    local = digits.substring(1);
  } else {
    local = digits;
  }

  if (local.isEmpty) return '';

  if (local.startsWith('1')) {
    // Mobile: 1X-XXX XXXX  (10 subscriber digits)
    final capped = local.length > 10 ? local.substring(0, 10) : local;
    final prefix = capped.substring(0, capped.length >= 2 ? 2 : capped.length);
    final mid = capped.length > 2
        ? capped.substring(2, capped.length >= 6 ? 6 : capped.length)
        : '';
    final end = capped.length > 6 ? capped.substring(6) : '';
    final buffer = StringBuffer('+60 $prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  } else {
    // Landline: X-XXX XXXX (9 subscriber digits)
    final capped = local.length > 9 ? local.substring(0, 9) : local;
    final prefix = capped.substring(0, 1);
    final mid = capped.length > 1
        ? capped.substring(1, capped.length >= 5 ? 5 : capped.length)
        : '';
    final end = capped.length > 5 ? capped.substring(5) : '';
    final buffer = StringBuffer('+60 $prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  }
}

/// Returns true when [value] holds a plausible Malaysian phone number
/// (9–10 subscriber digits after normalising the country code / trunk zero).
bool isValidMalaysianPhone(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  String local;
  if (digits.startsWith('60')) {
    local = digits.substring(2);
  } else if (digits.startsWith('0')) {
    local = digits.substring(1);
  } else {
    local = digits;
  }
  if (local.startsWith('1')) {
    // Mobile numbers: 9 or 10 subscriber digits.
    return local.length == 9 || local.length == 10;
  }
  // Landline numbers: 8 or 9 subscriber digits.
  return local.length == 8 || local.length == 9;
}

/// A [TextInputFormatter] that live-formats a Malaysian phone number and keeps
/// the caret at the end of the input.
class MalaysianPhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow clearing without reformatting.
    if (newValue.text.isEmpty) return newValue;

    final formatted = formatMalaysianPhone(newValue.text);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
