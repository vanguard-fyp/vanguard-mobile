import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/service/notification/firebase_messaging_service.dart';

/// A fresh install registers its push token before location is allowed; area
/// alerts then never reach it. The service re-registers on resume when that
/// changes (see FirebaseMessagingService.refreshRegistrationIfNeeded).
void main() {
  final now = DateTime(2026, 11, 15, 23, 30);
  bool refresh({
    DateTime? at,
    bool withPosition = false,
    bool locationAllowed = false,
  }) => FirebaseMessagingService.shouldRefreshRegistration(
    registeredAt: at,
    registeredWithPosition: withPosition,
    locationAllowed: locationAllowed,
    now: now,
  );

  test('never registered: register', () {
    expect(refresh(), isTrue);
  });

  test('registered without area, location now allowed: register again', () {
    final at = now.subtract(const Duration(minutes: 1));
    expect(refresh(at: at, locationAllowed: true), isTrue);
  });

  test('registered without area, still no permission: wait', () {
    final at = now.subtract(const Duration(minutes: 1));
    expect(refresh(at: at), isFalse);
  });

  test('registered with area recently: nothing to do', () {
    final at = now.subtract(const Duration(hours: 1));
    expect(refresh(at: at, withPosition: true, locationAllowed: true), isFalse);
  });

  test('registration older than the max age: refresh the area', () {
    final at = now.subtract(FirebaseMessagingService.registrationMaxAge);
    expect(refresh(at: at, withPosition: true, locationAllowed: true), isTrue);
  });
}
