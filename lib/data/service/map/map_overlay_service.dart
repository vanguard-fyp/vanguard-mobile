import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/service/interface/map/i_map_overlay_service.dart';

/// Real backend implementation of [IMapOverlayService].
///
/// Map overlays (affected areas + AI evacuation routes) are served by the
/// Vanguard API. Failures are thrown (never replaced with sample data) so the
/// map can tell the user the layer is unavailable.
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
    final decoded = await _getJson('/incidents/affected-areas', null);
    return _extractList(decoded, 'areas')
        .whereType<Map>()
        .map((e) => AffectedArea.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<EvacuationRoute>> fetchEvacuationRoutes({
    double? lat,
    double? lng,
  }) async {
    final params = (lat != null && lng != null)
        ? {'lat': lat.toString(), 'lng': lng.toString()}
        : null;
    final decoded = await _getJson('/incidents/evacuation-routes', params);
    return _extractList(decoded, 'routes')
        .whereType<Map>()
        .map((e) => EvacuationRoute.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<EvacuationRoute>> planEvacuation({
    required double lat,
    required double lng,
    String need = 'shelter',
  }) async {
    final headers = Map<String, String>.from(_jsonHeaders);
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {
      // Supabase not initialized — proceed without auth header.
    }

    // Finding nearby places, routing to several of them and the AI
    // explanation can take a while, so allow a longer wait than overlay reads.
    final response = await _client
        .post(
          Uri.parse('$_base/agents/evacuation/route'),
          headers: headers,
          body: jsonEncode({
            'origin': {'lat': lat, 'lng': lng},
            'need': need,
            'persist': false,
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Evacuation planner HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) throw Exception('Unexpected planner response');
    // A structured "no reachable destination" answer is a real result: [].
    if (decoded['error'] != null) return const [];
    final recommendation = decoded['recommendation'] as String?;
    final options = (decoded['options'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    return [
      for (var i = 0; i < options.length; i++)
        EvacuationRoute.fromAgentOption(
          Map<String, dynamic>.from(options[i]),
          recommendation: i == 0 ? recommendation : null,
        ),
    ].where((r) => r.points.length >= 2).toList();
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
