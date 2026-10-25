import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/incidents/hazard_prediction.dart';

/// AI early warnings for citizens: `GET {API_BASE_URL}/intelligence/predictions/public`.
///
/// The backend returns only warning-level predictions (the same score at
/// which it pushes an early warning to phones) and only public fields.
class PredictionService {
  PredictionService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _base => AppConfig.apiBaseUrl;

  /// JSON headers plus the signed-in user's token (the endpoint requires login).
  Map<String, String> get _headers {
    final headers = <String, String>{'Accept': 'application/json'};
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

  Future<List<HazardPrediction>> fetchPublic({int limit = 20}) async {
    final uri = Uri.parse(
      '$_base/intelligence/predictions/public',
    ).replace(queryParameters: {'limit': '$limit'});
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 20));
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception('Failed to fetch predictions: HTTP $code');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return [
      for (final e in decoded.whereType<Map>())
        HazardPrediction.fromJson(Map<String, dynamic>.from(e)),
    ];
  }
}
