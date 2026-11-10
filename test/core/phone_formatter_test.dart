import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';

/// Same accept/reject cases as the web `isValidMalaysianPhone`, so the profile
/// page, registration and the web dashboard agree on what a valid number is.
void main() {
  group('isValidMalaysianPhone', () {
    for (final ok in [
      '012-345 6789',
      '+60-12-345 6789',
      '+60123456789',
      '011-2345 6789',
      '03-1234 5678',
      '04-123 4567',
    ]) {
      test('accepts $ok', () => expect(isValidMalaysianPhone(ok), isTrue));
    }
    for (final bad in ['', '12345', '012-345 678', '011-2345 678', '03-123 4567', 'abc']) {
      test('rejects "$bad"', () => expect(isValidMalaysianPhone(bad), isFalse));
    }
  });

  test('stored E.164 number is shown in the typing style', () {
    expect(formatMalaysianPhone('+60123456789'), '+60-12-345 6789');
    expect(formatMalaysianPhone(''), '');
  });
}
