/// Lightweight data class representing the result of a TOTP MFA enrollment.
/// Replaces the Supabase SDK's [AuthMFAEnrollResponse] for testability and
/// to decouple the presentation layer from SDK types.
class MfaEnrollResult {
  const MfaEnrollResult({required this.factorId, this.qrUri});

  /// The factor ID assigned by the auth provider (used in challenge/verify calls).
  final String factorId;

  /// The `otpauth://` URI for rendering as a QR code in the UI.
  /// Null when the enrollment response does not include TOTP details.
  final String? qrUri;
}
