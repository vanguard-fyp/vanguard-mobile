import 'dart:math' as math;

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
    this.unavailable = const {},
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

  /// Layers whose source could not be reached on the last load ('incidents',
  /// 'affectedAreas', 'evacRoutes', 'facilities'). Shown as "data unavailable"
  /// rather than silently empty.
  final Set<String> unavailable;

  MapDataState copyWith({
    List<LocalIncident>? activeIncidents,
    List<AffectedArea>? affectedAreas,
    List<EvacuationRoute>? evacuationRoutes,
    List<NearbyContact>? facilities,
    Set<String>? visibleLayers,
    bool? isLoading,
    String? error,
    Set<String>? unavailable,
  }) {
    return MapDataState(
      activeIncidents: activeIncidents ?? this.activeIncidents,
      affectedAreas: affectedAreas ?? this.affectedAreas,
      evacuationRoutes: evacuationRoutes ?? this.evacuationRoutes,
      facilities: facilities ?? this.facilities,
      visibleLayers: visibleLayers ?? this.visibleLayers,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      unavailable: unavailable ?? this.unavailable,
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

  // ── AI evacuation plan cache ────────────────────────────────────────────
  // A plan is reused while the user stays within [_planReuseMeters] of where
  // it was made and it is younger than [_planMaxAge]; moving further (or the
  // plan expiring) triggers a fresh analysis. One in-flight request per need is
  // shared, so a tap during the background prefetch waits for the same call.
  static const _planReuseMeters = 250.0;
  static const _planMaxAge = Duration(minutes: 10);
  final Map<String, _PlanEntry> _planCache = {};
  final Map<String, Future<List<EvacuationRoute>>> _planInFlight = {};

  /// Personal AI evacuation plan for [lat]/[lng] (best first). Not stored in
  /// state: it is specific to this request and shown in the planner sheet.
  Future<List<EvacuationRoute>> planEvacuation({
    required double lat,
    required double lng,
    String need = 'shelter',
    bool forceRefresh = false,
  }) {
    final hit = _planCache[need];
    if (!forceRefresh &&
        hit != null &&
        DateTime.now().difference(hit.at) < _planMaxAge &&
        _metersBetween(hit.lat, hit.lng, lat, lng) <= _planReuseMeters) {
      return Future.value(hit.routes);
    }
    final pending = _planInFlight[need];
    if (!forceRefresh && pending != null) return pending;

    final future = _overlayService
        .planEvacuation(lat: lat, lng: lng, need: need)
        .then((routes) {
          _planCache[need] = _PlanEntry(lat, lng, DateTime.now(), routes);
          return routes;
        })
        .whenComplete(() => _planInFlight.remove(need));
    _planInFlight[need] = future;
    return future;
  }

  /// Prepares the plans for all three planner tabs in the background.
  /// Shelter goes first (most urgent, and it warms the server's place and
  /// route caches); medical and medicine then run together, reusing most of
  /// those routes. Errors are ignored: a tab that failed loads when opened.
  Future<void> prefetchEvacuationPlans({
    required double lat,
    required double lng,
  }) async {
    Future<void> plan(String need) async {
      try {
        await planEvacuation(lat: lat, lng: lng, need: need);
      } catch (_) {}
    }

    await plan('shelter');
    await Future.wait([plan('medical'), plan('medicine')]);
  }

  static double _metersBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371000.0;
    final p1 = lat1 * math.pi / 180, p2 = lat2 * math.pi / 180;
    final dp = (lat2 - lat1) * math.pi / 180,
        dl = (lng2 - lng1) * math.pi / 180;
    final a =
        math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  /// Loads all map data concurrently. Overlay/facility failures degrade
  /// gracefully to empty lists so the core map still renders.
  Future<void> loadMapData({double? lat, double? lng}) async {
    emit(state.copyWith(isLoading: true, error: null));
    final queryLat = lat ?? 3.0738;
    final queryLng = lng ?? 101.5183;

    final unavailable = <String>{};
    Future<List<T>> guard<T>(String layer, Future<List<T>> f) =>
        f.catchError((Object _) {
          unavailable.add(layer);
          return switch (layer) {
            'incidents' => state.activeIncidents.cast<T>(),
            'affectedAreas' => state.affectedAreas.cast<T>(),
            'evacRoutes' => state.evacuationRoutes.cast<T>(),
            'facilities' => state.facilities.cast<T>(),
            _ => <T>[],
          };
        });

    try {
      final results = await Future.wait([
        guard<LocalIncident>('incidents', _incidentService.fetchAll()),
        guard<AffectedArea>(
          'affectedAreas',
          _overlayService.fetchAffectedAreas(),
        ),
        guard<EvacuationRoute>(
          'evacRoutes',
          _overlayService.fetchEvacuationRoutes(lat: queryLat, lng: queryLng),
        ),
        // Real-world public facilities (shelters, hospitals, clinics, etc.) via Overpass OSM.
        guard<NearbyContact>(
          'facilities',
          _facilityService.fetchNearby(lat: queryLat, lng: queryLng),
        ),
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
              affectedPopulation: inc.affectedPopulation,
              populationState: inc.populationState,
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
          unavailable: unavailable,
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

class _PlanEntry {
  const _PlanEntry(this.lat, this.lng, this.at, this.routes);
  final double lat;
  final double lng;
  final DateTime at;
  final List<EvacuationRoute> routes;
}
