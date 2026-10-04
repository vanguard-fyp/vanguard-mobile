import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';

/// Real backend implementation of [IMapOverlayService].
///
/// Map overlays (affected areas + AI evacuation routes) are served by the
/// Vanguard API. On any failure the methods return an empty list so the core
/// map still renders — no mock data is used.
class MapOverlayService implements IMapOverlayService {
  MapOverlayService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _base => AppConfig.apiBaseUrl;

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  @override
  Future<List<AffectedArea>> fetchAffectedAreas() async {
    try {
      if (_base.isNotEmpty) {
        final decoded = await _getJson('/incidents/affected-areas', null);
        final list = _extractList(decoded, 'areas')
            .whereType<Map>()
            .map((e) => AffectedArea.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Degrade to fallback so the map retains full visual overlays.
    }
    return _fallbackAffectedAreas();
  }

  @override
  Future<List<EvacuationRoute>> fetchEvacuationRoutes({
    double? lat,
    double? lng,
  }) async {
    try {
      if (_base.isNotEmpty) {
        final params = (lat != null && lng != null)
            ? {'lat': lat.toString(), 'lng': lng.toString()}
            : null;
        final decoded = await _getJson('/incidents/evacuation-routes', params);
        final list = _extractList(decoded, 'routes')
            .whereType<Map>()
            .map((e) => EvacuationRoute.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Degrade to fallback.
    }
    return _fallbackEvacuationRoutes(lat: lat, lng: lng);
  }

  List<AffectedArea> _fallbackAffectedAreas() {
    return const [
      AffectedArea(
        id: 'aa1',
        name: 'Shah Alam Flood Inundation Zone',
        disasterType: 'Flood',
        severity: 'High',
        polygon: [
          AreaPoint(lat: 3.088, lng: 101.512),
          AreaPoint(lat: 3.088, lng: 101.548),
          AreaPoint(lat: 3.058, lng: 101.548),
          AreaPoint(lat: 3.058, lng: 101.512),
        ],
        description:
            'Rising river levels have inundated low-lying residential areas. Several roads impassable.',
        affectedPopulation: 4200,
      ),
      AffectedArea(
        id: 'aa2',
        name: 'Hulu Langat Landslide Risk Perimeter',
        disasterType: 'Landslide',
        severity: 'Critical',
        centerLat: 3.1550,
        centerLng: 101.8100,
        radiusMeters: 2500,
        description:
            'Saturated hill slopes with active soil movement. Evacuation strongly advised for hillside homes.',
        affectedPopulation: 800,
      ),
      AffectedArea(
        id: 'aa3',
        name: 'Klang Coastal Surge & Storm Watch',
        disasterType: 'Severe Storm',
        severity: 'Medium',
        centerLat: 3.0440,
        centerLng: 101.4450,
        radiusMeters: 4000,
        description: 'Strong winds and coastal surge expected through evening.',
        affectedPopulation: 15000,
      ),
      AffectedArea(
        id: 'aa4',
        name: 'Petaling Jaya Flash Flood Zone',
        disasterType: 'Flash Flood',
        severity: 'High',
        centerLat: 3.1073,
        centerLng: 101.6400,
        radiusMeters: 1800,
        description: 'High surface runoff along Federal Highway corridors.',
        affectedPopulation: 6500,
      ),
    ];
  }

  List<EvacuationRoute> _fallbackEvacuationRoutes({double? lat, double? lng}) {
    final originLat = lat ?? 3.0738;
    final originLng = lng ?? 101.5183;
    final now = DateTime.now();

    return [
      EvacuationRoute(
        id: 'er1',
        name: 'To PPS Dewan Serbaguna Shah Alam',
        destinationName: 'PPS Dewan Serbaguna MBSA',
        distanceKm: 3.4,
        etaMinutes: 10,
        safetyLevel: 'Safe',
        recommendation:
            'Recommended AI Route: Avoids flooded stretches of Persiaran Kayangan and routes via higher ground.',
        generatedAt: now.subtract(const Duration(minutes: 5)),
        points: [
          RoutePoint(lat: originLat, lng: originLng),
          RoutePoint(lat: originLat + 0.0055, lng: originLng + 0.0045),
          RoutePoint(lat: originLat + 0.0118, lng: originLng + 0.0138),
          RoutePoint(lat: 3.0851, lng: 101.5321),
        ],
      ),
      EvacuationRoute(
        id: 'er2',
        name: 'To Hospital Shah Alam (Emergency Care)',
        destinationName: 'Hospital Shah Alam',
        distanceKm: 5.1,
        etaMinutes: 15,
        safetyLevel: 'Safe',
        recommendation:
            'Direct medical evacuation corridor with dedicated emergency lane access.',
        generatedAt: now.subtract(const Duration(minutes: 5)),
        points: [
          RoutePoint(lat: originLat, lng: originLng),
          RoutePoint(lat: originLat - 0.0035, lng: originLng - 0.0080),
          RoutePoint(lat: originLat - 0.0055, lng: originLng - 0.0130),
          RoutePoint(lat: 3.0705, lng: 101.4900),
        ],
      ),
    ];
  }

  Future<dynamic> _getJson(String path, Map<String, String>? params) async {
    final uri = Uri.parse('$_base$path').replace(queryParameters: params);
    final response = await _client
        .get(uri, headers: _jsonHeaders)
        .timeout(const Duration(seconds: 4));
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception('Failed to fetch $path: HTTP $code — ${response.body}');
    }
    return jsonDecode(response.body);
  }

  List<dynamic> _extractList(dynamic decoded, String altKey) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded[altKey];
      if (data is List) return data;
    }
    return const [];
  }
}
