import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/overpass_nearby_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';

class MapDataState {
  const MapDataState({
    this.activeIncidents = const [],
    this.affectedAreas = const [],
    this.evacuationRoutes = const [],
    this.facilities = const [],
    this.visibleLayers = const {
      'incidents',
      'affectedAreas',
      'evacRoutes',
      'OsmShelter',
      'OsmHospital',
      'OsmClinic',
      'OsmPharmacy',
      'OsmFireStation',
      'OsmPolice',
    },
    this.isLoading = false,
    this.error,
  });

  final List<LocalIncident> activeIncidents;
  final List<AffectedArea> affectedAreas;
  final List<EvacuationRoute> evacuationRoutes;

  /// Real-world public emergency facilities (shelters, hospitals, clinics, fire
  /// stations, police, pharmacies) fetched live from OpenStreetMap Overpass.
  final List<NearbyContact> facilities;

  final Set<String> visibleLayers;
  final bool isLoading;
  final String? error;

  MapDataState copyWith({
    List<LocalIncident>? activeIncidents,
    List<AffectedArea>? affectedAreas,
    List<EvacuationRoute>? evacuationRoutes,
    List<NearbyContact>? facilities,
    Set<String>? visibleLayers,
    bool? isLoading,
    String? error,
  }) {
    return MapDataState(
      activeIncidents: activeIncidents ?? this.activeIncidents,
      affectedAreas: affectedAreas ?? this.affectedAreas,
      evacuationRoutes: evacuationRoutes ?? this.evacuationRoutes,
      facilities: facilities ?? this.facilities,
      visibleLayers: visibleLayers ?? this.visibleLayers,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class MapDataCubit extends Cubit<MapDataState> {
  MapDataCubit(
    this._incidentService,
    this._overlayService, {
    OverpassNearbyService? facilityService,
  }) : _facilityService = facilityService ?? OverpassNearbyService(),
       super(const MapDataState());

  final IncidentService _incidentService;
  final IMapOverlayService _overlayService;
  final OverpassNearbyService _facilityService;

  static const _hiddenIncidentStatuses = {
    'resolved',
    'archived',
    'rejected',
    'closed',
  };

  /// Loads all map data concurrently. Overlay/facility failures degrade
  /// gracefully to empty lists so the core map still renders.
  Future<void> loadMapData({double? lat, double? lng}) async {
    emit(state.copyWith(isLoading: true, error: null));
    final queryLat = lat ?? 3.0738;
    final queryLng = lng ?? 101.5183;

    try {
      final results = await Future.wait([
        _incidentService.fetchAll().catchError((_) => <LocalIncident>[]),
        _overlayService.fetchAffectedAreas().catchError(
          (_) => <AffectedArea>[],
        ),
        _overlayService
            .fetchEvacuationRoutes(lat: queryLat, lng: queryLng)
            .catchError((_) => <EvacuationRoute>[]),
        // Real-world public facilities (shelters, hospitals, clinics, etc.) via Overpass OSM.
        _facilityService
            .fetchNearby(lat: queryLat, lng: queryLng)
            .catchError((_) => <NearbyContact>[]),
      ]);

      // Filter out only dead/closed reports.
      final incidents = (results[0] as List<LocalIncident>)
          .where(
            (i) =>
                i.lat != null &&
                i.lng != null &&
                !_hiddenIncidentStatuses.contains(
                  i.status.toLowerCase().trim(),
                ),
          )
          .toList();

      final areas = List<AffectedArea>.from(results[1] as List<AffectedArea>);

      // Ensure every live incident has a visual hazard perimeter circle if not
      // already encompassed by an existing affected polygon.
      for (final inc in incidents) {
        final hasCoverage = areas.any((a) {
          if (a.centerLat != null && a.centerLng != null) {
            final dLat = (a.centerLat! - inc.lat!).abs();
            final dLng = (a.centerLng! - inc.lng!).abs();
            return dLat < 0.02 && dLng < 0.02;
          }
          return false;
        });

        if (!hasCoverage) {
          final radius = switch (inc.severity.toLowerCase().trim()) {
            'critical' => 2000.0,
            'high' => 1200.0,
            'medium' => 800.0,
            _ => 500.0,
          };
          areas.add(
            AffectedArea(
              id: 'inc_zone_${inc.id}',
              name: '${inc.title} Warning Zone',
              disasterType: inc.type.isNotEmpty ? inc.type : 'Incident',
              severity: inc.severity.isNotEmpty ? inc.severity : 'Medium',
              centerLat: inc.lat,
              centerLng: inc.lng,
              radiusMeters: radius,
              description: inc.description ?? 'Active disaster zone area.',
              affectedPopulation: inc.affectedPopulation ?? 500,
            ),
          );
        }
      }

      emit(
        state.copyWith(
          activeIncidents: incidents,
          affectedAreas: areas,
          evacuationRoutes: results[2] as List<EvacuationRoute>,
          facilities: results[3] as List<NearbyContact>,
          isLoading: false,
        ),
      );
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  void toggleLayer(String layerName) {
    final updated = Set<String>.from(state.visibleLayers);
    if (updated.contains(layerName)) {
      updated.remove(layerName);
    } else {
      updated.add(layerName);
    }
    emit(state.copyWith(visibleLayers: updated));
  }

  Future<void> refresh({double? lat, double? lng}) =>
      loadMapData(lat: lat, lng: lng);
}
