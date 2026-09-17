import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_nearby_contact_service.dart';

/// Real backend implementation of [INearbyContactService].
///
/// - `GET {API_BASE_URL}/emergency-contacts/nearby?lat=&lng=`
/// - `GET {API_BASE_URL}/emergency-contacts/nearby?q=`
///
/// The response body may be a bare JSON list or an object wrapping the list
/// under `data` or `contacts`.
class NearbyContactService implements INearbyContactService {
  NearbyContactService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  String get _base => dotenv.env['API_BASE_URL'] ?? '';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  @override
  Future<List<NearbyContact>> fetchNearby({
    required double lat,
    required double lng,
  }) {
    return _get({'lat': lat.toString(), 'lng': lng.toString()});
  }

  @override
  Future<List<NearbyContact>> searchByPlace(String query) {
    return _get({'q': query.trim()});
  }

  Future<List<NearbyContact>> _get(Map<String, String> params) async {
    final uri = Uri.parse(
      '$_base/emergency-contacts/nearby',
    ).replace(queryParameters: params);

    final response = await _client.get(uri, headers: _jsonHeaders);
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception(
        'Failed to fetch nearby contacts: HTTP $code — ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    return _extractList(decoded)
        .whereType<Map>()
        .map((e) => NearbyContact.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['contacts'];
      if (data is List) return data;
    }
    return const [];
  }
}
