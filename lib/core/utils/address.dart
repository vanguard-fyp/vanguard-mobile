/// Joins address pieces into one line without repeats.
///
/// A stored location is often already a full address ("Jalan X, 43000 Kajang,
/// Selangor, Malaysia"), so adding the district, state and postcode again
/// repeats them. Each piece is split on commas, and a part is dropped when an
/// earlier part already says it (same text, or contains it, as "43000" inside
/// "43000 Kajang"). A later, fuller part replaces a shorter one it contains.
String joinAddress(Iterable<String?> pieces) {
  final kept = <String>[];
  for (final piece in pieces) {
    if (piece == null) continue;
    for (final raw in piece.split(',')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final low = part.toLowerCase();
      if (kept.any((k) => _says(k.toLowerCase(), low))) continue;
      final at = kept.indexWhere((k) => _says(low, k.toLowerCase()));
      if (at < 0) {
        kept.add(part);
        continue;
      }
      // keep the fuller part where the first shorter one stood
      final rest = [
        for (var i = 0; i < kept.length; i++)
          if (i == at)
            part
          else if (i < at || !_says(low, kept[i].toLowerCase()))
            kept[i],
      ];
      kept
        ..clear()
        ..addAll(rest);
    }
  }
  return kept.join(', ');
}

/// Whether [whole] already contains [part] as whole words.
bool _says(String whole, String part) {
  if (whole == part) return true;
  return RegExp('(^|[^a-z0-9])${RegExp.escape(part)}(\$|[^a-z0-9])')
      .hasMatch(whole);
}
