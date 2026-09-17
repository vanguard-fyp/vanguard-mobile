class ForceMfaException implements Exception {
  final String factorId;
  
  ForceMfaException(this.factorId);
  
  @override
  String toString() => 'ForceMfaException: factorId=$factorId';
}