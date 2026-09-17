import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_nearby_contact_service.dart';

class NearbyContactsState {
  const NearbyContactsState({
    this.contacts = const [],
    this.isLoading = false,
    this.query = '',
    this.error,
  });

  final List<NearbyContact> contacts;
  final bool isLoading;

  /// The place-search query currently applied (empty = ordered by GPS).
  final String query;
  final String? error;

  NearbyContactsState copyWith({
    List<NearbyContact>? contacts,
    bool? isLoading,
    String? query,
    String? error,
    bool clearError = false,
  }) {
    return NearbyContactsState(
      contacts: contacts ?? this.contacts,
      isLoading: isLoading ?? this.isLoading,
      query: query ?? this.query,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Loads a directory of location-tagged emergency contacts, ordered by
/// proximity to the user (via GPS) or filtered to a searched place.
class NearbyContactsCubit extends Cubit<NearbyContactsState> {
  NearbyContactsCubit(this._service) : super(const NearbyContactsState());

  final INearbyContactService _service;

  /// Loads contacts nearest to the device's current location. Falls back to a
  /// place-agnostic listing if the position can't be obtained.
  Future<void> loadNearby() async {
    emit(state.copyWith(isLoading: true, query: '', clearError: true));
    try {
      final pos = await _bestEffortPosition();
      final contacts = pos != null
          ? await _service.fetchNearby(lat: pos.latitude, lng: pos.longitude)
          : await _service.searchByPlace('');
      emit(state.copyWith(contacts: contacts, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  /// Filters the directory to a searched place / region name.
  Future<void> searchPlace(String query) async {
    emit(state.copyWith(isLoading: true, query: query, clearError: true));
    try {
      final contacts = await _service.searchByPlace(query);
      emit(state.copyWith(contacts: contacts, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  Future<Position?> _bestEffortPosition() async {
    try {
      return await Geolocator.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }
}
