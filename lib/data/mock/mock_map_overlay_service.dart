import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';

/// Offline, deterministic mock for [IMapOverlayService].
///
/// Provides believable affected-area polygons/circles and AI-recommended
/// evacuation routes around the Klang Valley so the map layers can be exercised
/// before the Vanguard API implements these endpoints. Swap for
/// [MapOverlayService] via `APP_DATA_MODE=api`.
class MockMapOverlayService implements IMapOverlayService {
  @override
  Future<List<AffectedArea>> fetchAffectedAreas() async {
    await Future.delayed(const Duration(milliseconds: 400));
    return [
      // Polygon flood zone around Shah Alam.
      const AffectedArea(
        id: 'aa1',
        name: 'Shah Alam flood zone',
        disasterType: 'Flood',
        severity: 'High',
        polygon: [
          AreaPoint(lat: 3.085, lng: 101.510),
          AreaPoint(lat: 3.085, lng: 101.545),
          AreaPoint(lat: 3.060, lng: 101.545),
          AreaPoint(lat: 3.060, lng: 101.510),
        ],
        description:
            'Rising river levels have inundated low-lying residential areas. '
            'Several roads impassable.',
        affectedPopulation: 4200,
      ),
      // Circular landslide-risk zone (radius-based).
      const AffectedArea(
        id: 'aa2',
        name: 'Hulu Langat landslide risk',
        disasterType: 'Landslide',
        severity: 'Critical',
        centerLat: 3.1550,
        centerLng: 101.8100,
        radiusMeters: 2500,
        description:
            'Saturated hill slopes with active soil movement. Evacuation '
            'strongly advised for hillside homes.',
        affectedPopulation: 800,
      ),
      // Circular storm-impact zone.
      const AffectedArea(
        id: 'aa3',
        name: 'Klang storm-surge watch',
        disasterType: 'Severe Storm',
        severity: 'Medium',
        centerLat: 3.0440,
        centerLng: 101.4450,
        radiusMeters: 4000,
        description: 'Strong winds and coastal surge expected through evening.',
        affectedPopulation: 15000,
      ),
    ];
  }

  @override
  Future<List<EvacuationRoute>> fetchEvacuationRoutes({
    double? lat,
    double? lng,
  }) async {
    await Future.delayed(const Duration(milliseconds: 400));
    return [
      const EvacuationRoute(
        id: 'er1',
        name: 'To PPS Dewan Shah Alam',
        destinationName: 'PPS Dewan Serbaguna Shah Alam',
        distanceKm: 3.6,
        etaMinutes: 11,
        safetyLevel: 'Safe',
        recommendation:
            'Recommended: avoids the flooded stretch of Persiaran Kayangan '
            'and stays on higher-ground roads.',
        points: [
          RoutePoint(lat: 3.0733, lng: 101.5185),
          RoutePoint(lat: 3.0790, lng: 101.5230),
          RoutePoint(lat: 3.0851, lng: 101.5321),
        ],
      ),
      const EvacuationRoute(
        id: 'er2',
        name: 'To Hospital Shah Alam',
        destinationName: 'Hospital Shah Alam',
        distanceKm: 5.2,
        etaMinutes: 16,
        safetyLevel: 'Caution',
        recommendation:
            'Alternate medical route. Minor congestion near the interchange; '
            'passable but slower.',
        points: [
          RoutePoint(lat: 3.0733, lng: 101.5185),
          RoutePoint(lat: 3.0700, lng: 101.5100),
          RoutePoint(lat: 3.0680, lng: 101.5050),
        ],
      ),
    ];
  }
}
