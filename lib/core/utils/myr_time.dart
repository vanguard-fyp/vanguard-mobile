/// Malaysia time (MYT, UTC+8) helpers.
///
/// The whole system runs on Malaysian time, so every timestamp shown to the
/// user is converted with [MyrTime.myr], whatever timezone the phone is set
/// to. Keep the original [DateTime] for arithmetic ("5 min ago",
/// comparisons); use `.myr` only when reading calendar fields or formatting.
library;

extension MyrTime on DateTime {
  /// The same instant as Malaysian wall-clock time (fields read as MYT).
  DateTime get myr => toUtc().add(const Duration(hours: 8));
}

/// Current Malaysian wall-clock time (for display only).
DateTime myrNow() => DateTime.now().myr;

/// [t] as an ISO-8601 timestamp in Malaysian time with its explicit offset,
/// e.g. `2026-10-25T14:30:05+08:00` — for timestamps sent to the backend.
String myrIso(DateTime t) {
  final m = t.myr;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${m.year.toString().padLeft(4, '0')}-${two(m.month)}-${two(m.day)}'
      'T${two(m.hour)}:${two(m.minute)}:${two(m.second)}+08:00';
}
