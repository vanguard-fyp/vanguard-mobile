import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import 'package:vanguard_mobile/data/mock/mock_map_overlay_service.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';

/// Real backend implementation of [IMapOverlayService] with graceful mock fallback.
class MapOverlayService implements IMapOverlayService {
  MapOverlayService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final MockMapOverlayService _mockFallback = MockMapOverlayService();

  String get _base => dotenv.env['API_BASE_URL'] ?? '';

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
      // Fallback below
    }
    return _mockFallback.fetchAffectedAreas();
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
      // Fallback below
    }
    return _mockFallback.fetchEvacuationRoutes(lat: lat, lng: lng);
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
