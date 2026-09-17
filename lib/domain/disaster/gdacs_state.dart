import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';

/// State for [GdacsCubit].
///
/// Holds both local (bounding-box) and global GDACS alert lists, a loading
/// flag, and an optional error message.
class GdacsState {
  const GdacsState({
    this.localAlerts = const [],
    this.globalAlerts = const [],
    this.isLoading = false,
    this.error,
  });

  /// Alerts filtered to the user's current location (or UAE bounding box
  /// as a fallback).
  final List<GdacsEvent> localAlerts;

  /// All hazard alerts with no geographic filter.
  final List<GdacsEvent> globalAlerts;

  /// `true` while either [loadLocalAlerts] or [loadGlobalAlerts] is in
  /// progress.
  final bool isLoading;

  /// Non-null when the most recent fetch operation failed.
  final String? error;

  GdacsState copyWith({
    List<GdacsEvent>? localAlerts,
    List<GdacsEvent>? globalAlerts,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return GdacsState(
      localAlerts: localAlerts ?? this.localAlerts,
      globalAlerts: globalAlerts ?? this.globalAlerts,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
