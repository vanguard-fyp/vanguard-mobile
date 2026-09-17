import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/data/service/interface/announcement/i_announcement_service.dart';

/// Pure data service for active announcements served by the Vanguard FastAPI
/// backend under `/api/v1`.
class AnnouncementService implements IAnnouncementService {
  AnnouncementService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  /// Base URL sourced from dotenv, e.g. `http://10.0.2.2:8000/api/v1`.
  String get _base => dotenv.env['API_BASE_URL'] ?? '';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// `GET {base}/announcements?active=true`.
  ///
  /// Parses the response into a list of [Announcement]. The body may be a bare
  /// JSON list or an object wrapping the list under `data` or `announcements`.
  @override
  Future<List<Announcement>> fetchActive() async {
    final uri = Uri.parse('$_base/announcements')
        .replace(queryParameters: const {'active': 'true'});

    final response = await _client.get(uri, headers: _jsonHeaders);
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception(
        'Failed to fetch announcements: HTTP $code — ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    return _extractList(decoded)
        .whereType<Map>()
        .map((e) => Announcement.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['announcements'];
      if (data is List) return data;
    }
    return const [];
  }
}
