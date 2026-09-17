import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/model/map/map_poi.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/map/map_poi_service.dart';

class MapDataState {
  const MapDataState({
    this.pois = const [],
    this.activeIncidents = const [],
    this.affectedAreas = const [],
    this.evacuationRoutes = const [],
    this.visibleLayers = const {
      'incidents',
      'affectedAreas',
      'evacRoutes',
      'Shelter',
      'Hospital',
      'LogisticsHub',
      'RoadClosure',
    },
    this.isLoading = false,
    this.error,
  });

  final List<MapPoi> pois;
  final List<LocalIncident> activeIncidents;
  final List<AffectedArea> affectedAreas;
  final List<EvacuationRoute> evacuationRoutes;
  final Set<String> visibleLayers;
  final bool isLoading;
  final String? error;

  MapDataState copyWith({
    List<MapPoi>? pois,
    List<LocalIncident>? activeIncidents,
    List<AffectedArea>? affectedAreas,
    List<EvacuationRoute>? evacuationRoutes,
    Set<String>? visibleLayers,
    bool? isLoading,
    String? error,
  }) {
    return MapDataState(
      pois: pois ?? this.pois,
      activeIncidents: activeIncidents ?? this.activeIncidents,
      affectedAreas: affectedAreas ?? this.affectedAreas,
      evacuationRoutes: evacuationRoutes ?? this.evacuationRoutes,
      visibleLayers: visibleLayers ?? this.visibleLayers,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class MapDataCubit extends Cubit<MapDataState> {
  MapDataCubit(this._poiService, this._incidentService, this._overlayService)
    : super(const MapDataState());

  final MapPoiService _poiService;
  final IncidentService _incidentService;
  final IMapOverlayService _overlayService;

  /// Loads all map data concurrently. Overlay failures (affected areas /
  /// evacuation routes) degrade gracefully to empty lists so the core map
  /// (POIs + incidents) still renders.
  Future<void> loadMapData({double? lat, double? lng}) async {
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final results = await Future.wait([
        _poiService.fetchPois().catchError((_) => <MapPoi>[]),
        _incidentService
            .fetchAll(statusFilter: 'Active,Responding')
            .catchError((_) => <LocalIncident>[]),
        _overlayService.fetchAffectedAreas().catchError(
          (_) => <AffectedArea>[],
        ),
        _overlayService
            .fetchEvacuationRoutes(lat: lat, lng: lng)
            .catchError((_) => <EvacuationRoute>[]),
      ]);
      emit(
        state.copyWith(
          pois: results[0] as List<MapPoi>,
          activeIncidents: results[1] as List<LocalIncident>,
          affectedAreas: results[2] as List<AffectedArea>,
          evacuationRoutes: results[3] as List<EvacuationRoute>,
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
