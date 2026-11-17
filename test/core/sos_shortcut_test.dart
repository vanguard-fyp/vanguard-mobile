import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/core/sos_shortcut.dart';

void main() {
  test('a recent shortcut request fires once', () {
    SosShortcut.requested.value = DateTime.now();
    expect(SosShortcut.take(), isTrue);
    expect(SosShortcut.take(), isFalse);
  });

  test('an old request is dropped instead of sending an SOS', () {
    SosShortcut.requested.value = DateTime.now().subtract(
      const Duration(minutes: 30),
    );
    expect(SosShortcut.take(), isFalse);
    expect(SosShortcut.requested.value, isNull);
  });
}
