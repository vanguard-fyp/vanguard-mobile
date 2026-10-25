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
