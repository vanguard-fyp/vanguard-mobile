import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/data/service/interface/incidents/i_insight_service.dart';

/// Real backend implementation of [IInsightService].
///
/// Calls `GET {API_BASE_URL}/incidents/insights` with a `scope` query param
/// (and optional `lat`/`lng`/`q`). The response body may be a bare insight
/// object or wrapped under `data` / `insight`.
class InsightService implements IInsightService {
  InsightService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _base => AppConfig.apiBaseUrl;

  /// JSON headers plus the signed-in user's token (the endpoint requires login).
  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {
      // Supabase not initialized — proceed without auth header.
    }
    return headers;
  }

  @override
  Future<IncidentInsight> fetchInsight({
    required String scope,
    double? lat,
    double? lng,
    String? query,
  }) async {
    final params = <String, String>{'scope': scope};
    if (lat != null && lng != null) {
      params['lat'] = lat.toString();
      params['lng'] = lng.toString();
    }
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }

    final uri = Uri.parse(
      '$_base/incidents/insights',
    ).replace(queryParameters: params);

    // The backend may call an LLM on a cache miss, so allow a generous wait.
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 45));
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception('Failed to fetch insight: HTTP $code — ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    return IncidentInsight.fromJson(_extractObject(decoded));
  }

  Map<String, dynamic> _extractObject(dynamic decoded) {
    if (decoded is Map) {
      final wrapped = decoded['data'] ?? decoded['insight'];
      if (wrapped is Map) return Map<String, dynamic>.from(wrapped);
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception('Unexpected response shape: expected a JSON object.');
  }
}
