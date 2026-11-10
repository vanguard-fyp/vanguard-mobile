import 'package:flutter/services.dart';

/// Shared Malaysian phone-number helpers for the mobile app.
///
/// Mirrors the web `PhoneInput` behaviour: strips non-digits, normalises the
/// country code, and auto-spaces to `+60 1X-XXX XXXX` (mobile) or
/// `+60 X-XXX XXXX` (landline) as the user types. Reuse [MalaysianPhoneFormatter]
/// on any phone `TextField`/`TextFormField` and [isValidMalaysianPhone] for
/// validation.

/// Formats raw input into a canonical Malaysian number matching the web style:
///   `+60-11-XXXX XXXX`  (011 prefix, 10 subscriber digits)
///   `+60-1X-XXX XXXX`   (other mobile 01X, 9 subscriber digits)
///   `+60-3-XXXX XXXX`   (KL/Putrajaya landline, 9 subscriber digits)
///   `+60-X-XXX XXXX`    (regional landlines 04–09, 8 subscriber digits)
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

  if (local.startsWith('11')) {
    // 011 prefix: +60-11-XXXX XXXX (10 subscriber digits: 11 + 8)
    final capped = local.length > 10 ? local.substring(0, 10) : local;
    final prefix = '11';
    final rest = capped.length > 2 ? capped.substring(2) : '';
    final mid = rest.length >= 4 ? rest.substring(0, 4) : rest;
    final end = rest.length > 4 ? rest.substring(4) : '';
    final buffer = StringBuffer('+60-$prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  } else if (local.startsWith('1')) {
    // Other mobile 01X: +60-1X-XXX XXXX (9 subscriber digits: 1X + 7)
    final capped = local.length > 9 ? local.substring(0, 9) : local;
    final prefix = capped.length >= 2 ? capped.substring(0, 2) : capped;
    final rest = capped.length > 2 ? capped.substring(2) : '';
    final mid = rest.length >= 3 ? rest.substring(0, 3) : rest;
    final end = rest.length > 3 ? rest.substring(3) : '';
    final buffer = StringBuffer('+60-$prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  } else if (local.startsWith('3')) {
    // KL/Putrajaya landline: +60-3-XXXX XXXX (9 subscriber digits: 3 + 8)
    final capped = local.length > 9 ? local.substring(0, 9) : local;
    final prefix = '3';
    final rest = capped.length > 1 ? capped.substring(1) : '';
    final mid = rest.length >= 4 ? rest.substring(0, 4) : rest;
    final end = rest.length > 4 ? rest.substring(4) : '';
    final buffer = StringBuffer('+60-$prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  } else {
    // Regional landlines 04–09: +60-X-XXX XXXX (8 subscriber digits: X + 7)
    final capped = local.length > 8 ? local.substring(0, 8) : local;
    final prefix = capped.substring(0, 1);
    final rest = capped.length > 1 ? capped.substring(1) : '';
    final mid = rest.length >= 3 ? rest.substring(0, 3) : rest;
    final end = rest.length > 3 ? rest.substring(3) : '';
    final buffer = StringBuffer('+60-$prefix');
    if (mid.isNotEmpty) buffer.write('-$mid');
    if (end.isNotEmpty) buffer.write(' $end');
    return buffer.toString();
  }
}

/// Returns true when [value] holds a plausible Malaysian phone number,
/// mirroring the web [isValidMalaysianPhone] validation rules exactly.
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
  if (local.isEmpty) return false;
  if (local.startsWith('11')) {
    return local.length == 10; // 11 + 8 digits
  }
  if (local.startsWith('1')) {
    return local.length == 9; // 1X + 7 digits
  }
  if (local.startsWith('3')) {
    return local.length == 9; // 3 + 8 digits (KL landline)
  }
  // Regional landlines 04–09: X + 7 digits
  return local.length == 8;
}

/// [value] in the app's display style when it is a valid Malaysian number
/// (e.g. `0123456789` → `+60-12-345 6789`); anything else is shown as saved,
/// so an overseas or unusual number is never mangled.
String displayPhone(String value) =>
    isValidMalaysianPhone(value) ? formatMalaysianPhone(value) : value;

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
