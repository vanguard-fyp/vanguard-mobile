import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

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

  String get _base => dotenv.env['API_BASE_URL'] ?? '';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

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

    final response = await _client.get(uri, headers: _jsonHeaders);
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
