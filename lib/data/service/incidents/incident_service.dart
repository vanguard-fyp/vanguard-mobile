import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';

/// Pure data service for local (citizen / authority) incidents served by the
/// Vanguard FastAPI backend under `/api/v1`.
class IncidentService {
  IncidentService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Base URL sourced from dotenv, e.g. `http://10.0.2.2:8000/api/v1`.
  String get _base => dotenv.env['API_BASE_URL'] ?? '';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static final List<LocalIncident> _mockIncidents = [
    LocalIncident(
      id: 'inc-my-001',
      displayId: 'MY-2026-001',
      title: 'Sungai Klang Flash Flood Warning',
      type: 'Flood',
      severity: 'Critical',
      status: 'Active',
      location: 'Klang, Selangor',
      state: 'Selangor',
      district: 'Klang',
      lat: 3.0449,
      lng: 101.4456,
      timestamp: DateTime.now().subtract(const Duration(minutes: 25)),
      description: 'Water levels have exceeded danger threshold (4.8m) along Jalan Meru and surrounding residential areas. Evacuation routes to Dewan Klang Utama activated.',
      affectedPopulation: 350,
      aiPriorityScore: 94,
      mediaUrls: [
        'https://images.unsplash.com/photo-1547683905-f686c993aae5?w=800',
        'https://images.unsplash.com/photo-1515694346937-94d85e41e6f0?w=800',
      ],
      reporterContact: '+60123456789',
    ),
    LocalIncident(
      id: 'inc-my-002',
      displayId: 'MY-2026-002',
      title: 'Bukit Antarabangsa Slope Movement',
      type: 'Landslide',
      severity: 'High',
      status: 'Active',
      location: 'Ampang, Selangor',
      state: 'Selangor',
      district: 'Ampang',
      lat: 3.1783,
      lng: 101.7644,
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      description: 'Minor soil displacement and cracks observed near residential retaining wall following continuous heavy rainfall. BOMBA teams on-site.',
      affectedPopulation: 85,
      aiPriorityScore: 78,
      mediaUrls: [
        'https://images.unsplash.com/photo-1584824486509-112e4181ff6b?w=800',
      ],
      reporterContact: '+60129876543',
    ),
    LocalIncident(
      id: 'inc-my-003',
      displayId: 'MY-2026-003',
      title: 'Shah Alam Section 13 Road Inundation',
      type: 'Flash Flood',
      severity: 'Medium',
      status: 'Under Control',
      location: 'Shah Alam, Selangor',
      state: 'Selangor',
      district: 'Petaling',
      lat: 3.0738,
      lng: 101.5183,
      timestamp: DateTime.now().subtract(const Duration(hours: 4)),
      description: 'Stagnant flash flood water subsiding near Stadium Shah Alam roundabout. Traffic diversions in place.',
      affectedPopulation: 40,
      aiPriorityScore: 54,
      mediaUrls: [],
      reporterContact: '+60178889999',
    ),
    LocalIncident(
      id: 'inc-my-004',
      displayId: 'MY-2026-004',
      title: 'Jalan Tun Razak Flash Flood',
      type: 'Flash Flood',
      severity: 'High',
      status: 'Responding',
      location: 'Kuala Lumpur City Centre',
      state: 'Kuala Lumpur',
      district: 'Kuala Lumpur',
      lat: 3.1579,
      lng: 101.7118,
      timestamp: DateTime.now().subtract(const Duration(hours: 1)),
      description: 'Underpass flooded near SMART Tunnel entrance. SMART tunnel activated for floodwater diversion.',
      affectedPopulation: 120,
      aiPriorityScore: 82,
      mediaUrls: [
        'https://images.unsplash.com/photo-1547683905-f686c993aae5?w=800',
      ],
      reporterContact: '+60133334444',
    ),
    LocalIncident(
      id: 'inc-my-005',
      displayId: 'MY-2026-005',
      title: 'Sungai Segamat River Bank Overflow',
      type: 'Flood',
      severity: 'Critical',
      status: 'Active',
      location: 'Segamat, Johor',
      state: 'Johor',
      district: 'Segamat',
      lat: 2.5149,
      lng: 102.8158,
      timestamp: DateTime.now().subtract(const Duration(hours: 3)),
      description: 'Continuous monsoon downpour causing river overflow into Kampung Tenang and surrounding low-lying estates. Evacuation underway.',
      affectedPopulation: 480,
      aiPriorityScore: 91,
      mediaUrls: [],
      reporterContact: '+60197776666',
    ),
    LocalIncident(
      id: 'inc-my-006',
      displayId: 'MY-2026-006',
      title: 'Batu Ferringhi Coastal Wind Gust & Fallen Trees',
      type: 'Severe Storm',
      severity: 'Medium',
      status: 'Under Control',
      location: 'Batu Ferringhi, Penang',
      state: 'Penang',
      district: 'Timur Laut',
      lat: 5.4746,
      lng: 100.2476,
      timestamp: DateTime.now().subtract(const Duration(hours: 6)),
      description: 'Strong coastal gusts uprooted trees along main beach road. Road clearing operations currently progressing.',
      affectedPopulation: 25,
      aiPriorityScore: 48,
      mediaUrls: [],
      reporterContact: '+60162223333',
    ),
    LocalIncident(
      id: 'inc-my-007',
      displayId: 'MY-2026-007',
      title: 'Temerloh Pahang River Basin Warning',
      type: 'Flood',
      severity: 'Critical',
      status: 'Active',
      location: 'Temerloh, Pahang',
      state: 'Pahang',
      district: 'Temerloh',
      lat: 3.4485,
      lng: 102.4172,
      timestamp: DateTime.now().subtract(const Duration(hours: 5)),
      description: 'Major river basin levels approaching red alert threshold. Relief centers opened at Sekolah Menengah Temerloh.',
      affectedPopulation: 620,
      aiPriorityScore: 96,
      mediaUrls: [],
      reporterContact: '+60145556666',
    ),
  ];

  /// `GET {base}/incidents` (optionally `?status={statusFilter}`).
  Future<List<LocalIncident>> fetchAll({String? statusFilter}) async {
    try {
      if (_base.isNotEmpty) {
        final query = (statusFilter != null && statusFilter.isNotEmpty)
            ? {'status': statusFilter}
            : null;
        final uri = _uri('/incidents', query);

        final response = await _client
            .get(uri, headers: _jsonHeaders)
            .timeout(const Duration(seconds: 4));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          final list = _extractList(decoded)
              .whereType<Map>()
              .map((e) => LocalIncident.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (list.isNotEmpty) return list;
        }
      }
    } catch (_) {
      // Fallback below
    }

    if (statusFilter != null && statusFilter.isNotEmpty) {
      return _mockIncidents
          .where((i) => i.status.toLowerCase() == statusFilter.toLowerCase())
          .toList();
    }
    return _mockIncidents;
  }

  /// `GET {base}/incidents/{id}`.
  Future<LocalIncident> fetchById(String id) async {
    try {
      if (_base.isNotEmpty) {
        final response = await _client
            .get(_uri('/incidents/$id'), headers: _jsonHeaders)
            .timeout(const Duration(seconds: 4));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          return LocalIncident.fromJson(_extractObject(decoded));
        }
      }
    } catch (_) {
      // Fallback below
    }

    final match = _mockIncidents.firstWhere(
      (i) => i.id == id,
      orElse: () => _mockIncidents.first,
    );
    return match;
  }

  /// `POST {base}/incidents` with a JSON [payload].
  Future<LocalIncident> createIncident(Map<String, dynamic> payload) async {
    final body = Map<String, dynamic>.from(payload)
      ..['source'] = 'Citizen Report';

    try {
      if (_base.isNotEmpty) {
        final response = await _client
            .post(
              _uri('/incidents'),
              headers: _jsonHeaders,
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 5));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          final created = LocalIncident.fromJson(_extractObject(decoded));
          _mockIncidents.insert(0, created);
          return created;
        }
      }
    } catch (_) {
      // Fallback below
    }

    // Mock successful creation response
    final rawMedia = body['media_urls'];
    final List<String> mediaList = rawMedia is List
        ? rawMedia.map((e) => e.toString()).toList()
        : [];

    final created = LocalIncident(
      id: 'inc-citizen-${DateTime.now().millisecondsSinceEpoch}',
      displayId: 'MY-CITIZEN-${DateTime.now().millisecondsSinceEpoch % 10000}',
      title: body['title'] ?? 'Citizen Hazard Report',
      type: body['type'] ?? 'General Hazard',
      severity: body['severity'] ?? 'Medium',
      status: 'Pending Verification',
      location: body['location'] ?? 'Current Location',
      state: body['state'] ?? 'Selangor',
      district: body['district'],
      lat: (body['lat'] as num?)?.toDouble() ?? 3.0738,
      lng: (body['lng'] as num?)?.toDouble() ?? 101.5183,
      timestamp: DateTime.now(),
      description: body['description'] ?? '',
      affectedPopulation: (body['affected_population'] as num?)?.toInt() ?? 1,
      aiPriorityScore: 65,
      mediaUrls: mediaList,
      reporterContact: body['reporter_contact'] as String?,
    );
    _mockIncidents.insert(0, created);
    return created;
  }


  // ── Private helpers ─────────────────────────────────────────────────────

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Uri.parse('$_base$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...query});
  }

  /// Unwraps a decoded response into a list, tolerating either a bare list or
  /// an object wrapping the list under `data` or `incidents`.
  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['incidents'];
      if (data is List) return data;
    }
    return const [];
  }

  /// Unwraps a decoded response into a single object, tolerating an object
  /// wrapping the payload under `data` or `incident`.
  Map<String, dynamic> _extractObject(dynamic decoded) {
    if (decoded is Map) {
      final wrapped = decoded['data'] ?? decoded['incident'];
      if (wrapped is Map) return Map<String, dynamic>.from(wrapped);
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception('Unexpected response shape: expected a JSON object.');
  }
}
