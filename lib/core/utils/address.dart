/// Joins address pieces into one line without repeats.
///
/// A stored location is often already a full address ("Jalan X, 43000 Kajang,
/// Selangor, Malaysia"), so adding the district, state and postcode again
/// repeated them. Each piece is split on commas and a part is dropped when it
/// was already said (ignoring case and any postcode, so "Kajang" after
/// "43000 Kajang" goes). A bare postcode is dropped when an earlier part holds
/// it, and a later part holding it replaces the bare postcode. Names only
/// match whole, so "Perak" stays next to "Hilir Perak".
String joinAddress(Iterable<String?> pieces) {
  final kept = <String>[];
  for (final piece in pieces) {
    if (piece == null) continue;
    for (final raw in piece.split(',')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final name = _name(part);
      final said = kept.any(
        (k) => (name.isNotEmpty && _name(k) == name) || _holds(k, part),
      );
      if (said) continue;
      final bare = kept.indexWhere((k) => _holds(part, k));
      if (bare < 0) {
        kept.add(part);
      } else {
        kept[bare] = part;
      }
    }
  }
  return kept.join(', ');
}

/// The part without its postcode, lower-cased: "43000 Kajang" is "kajang".
String _name(String part) => part
    .replaceAll(RegExp(r'\d+'), ' ')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();

/// Whether [whole] contains the postcode [code] as its own number.
bool _holds(String whole, String code) =>
    RegExp(r'^\d+$').hasMatch(code) &&
    RegExp(r'(^|\D)' + code + r'(\D|$)').hasMatch(whole);
