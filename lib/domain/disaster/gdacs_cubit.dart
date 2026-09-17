import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/service/incidents/gdacs_service.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_state.dart';

/// Cubit that owns all GDACS disaster-alert state.
///
/// Replaces the Riverpod [gdacsAlertProvider], [gdacsGlobalProvider], and
/// [filteredGlobalGdacsProvider] from `gdacs_provider.dart`.
class GdacsCubit extends Cubit<GdacsState> {
  GdacsCubit(this._service) : super(const GdacsState());

  final GdacsService _service;
  final _locationService = LocationService();

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Fetches GDACS alerts bounded to the user's current location.
  ///
  /// Uses the UAE bounding box as a fallback when location is unavailable.
  /// Replaces `gdacsAlertProvider`.
  Future<void> loadLocalAlerts() async {
    emit(state.copyWith(isLoading: true, clearError: true));

    try {
      Position? position;
      try {
        position = await _locationService.getCurrentLocation();
      } catch (_) {
        // Location unavailable — GdacsService will use the UAE fallback.
        position = null;
      }

      final alerts = await _service.fetchLocalAlerts(position);
      emit(state.copyWith(localAlerts: alerts, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  /// Fetches all GDACS alerts globally, with no geographic filter.
  ///
  /// Replaces `gdacsGlobalProvider`.
  Future<void> loadGlobalAlerts() async {
    emit(state.copyWith(isLoading: true, clearError: true));

    try {
      final alerts = await _service.fetchGlobalAlerts();
      emit(state.copyWith(globalAlerts: alerts, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  /// Synchronously filters [state.globalAlerts] by [query].
  ///
  /// Matches case-insensitively against the event title, description, and
  /// affected countries.  Returns the full list when [query] is empty.
  /// Replaces `filteredGlobalGdacsProvider`.
  List<GdacsEvent> filterGlobal(String query) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return state.globalAlerts;

    return state.globalAlerts.where((event) {
      return event.title.toLowerCase().contains(q) ||
          event.description.toLowerCase().contains(q) ||
          (event.affectedCountries?.toLowerCase().contains(q) ?? false);
    }).toList();
  }
}
