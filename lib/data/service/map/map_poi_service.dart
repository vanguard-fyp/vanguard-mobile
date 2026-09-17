import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/data/model/map/map_poi.dart';

/// Pure data service for map points of interest (shelters, hospitals,
/// logistics hubs, road closures) served by the Vanguard FastAPI backend.
class MapPoiService {
  MapPoiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Base URL sourced from dotenv, e.g. `http://10.0.2.2:8000/api/v1`.
  String get _base => dotenv.env['API_BASE_URL'] ?? '';

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static const List<MapPoi> _mockPois = [
    MapPoi(
      id: 'poi_sh_1',
      name: 'PPS Dewan Serbaguna Seksyen 13',
      category: 'Shelter',
      lat: 3.0851,
      lng: 101.5321,
      status: 'Active',
      capacityCurrent: 140,
      capacityMax: 350,
      contact: '03-5510 1234',
      address: 'Persiaran Sukan, Seksyen 13, 40100 Shah Alam, Selangor',
    ),
    MapPoi(
      id: 'poi_sh_2',
      name: 'PPS Kompleks Sukan Shah Alam',
      category: 'Shelter',
      lat: 3.0780,
      lng: 101.5260,
      status: 'Active',
      capacityCurrent: 85,
      capacityMax: 500,
      contact: '03-5519 8899',
      address: 'Seksyen 13, 40100 Shah Alam, Selangor',
    ),
    MapPoi(
      id: 'poi_sh_3',
      name: 'PPS Dewan MBSA Taman Sri Muda',
      category: 'Shelter',
      lat: 3.0270,
      lng: 101.5380,
      status: 'Active',
      capacityCurrent: 210,
      capacityMax: 400,
      contact: '03-5121 4455',
      address: 'Jalan Sabak 25/11, Taman Sri Muda, 40400 Shah Alam',
    ),
    MapPoi(
      id: 'poi_hosp_1',
      name: 'Hospital Shah Alam',
      category: 'Hospital',
      lat: 3.0680,
      lng: 101.5050,
      status: 'Operational',
      contact: '03-5526 3000',
      address: 'Persiaran Kayangan, Seksyen 7, 40000 Shah Alam',
    ),
    MapPoi(
      id: 'poi_log_1',
      name: 'Bomba Shah Alam Rescue & Logistics Base',
      category: 'LogisticsHub',
      lat: 3.0720,
      lng: 101.5160,
      status: 'Active',
      contact: '03-5510 6666',
      address: 'Balai Bomba & Penyelamat Shah Alam, Persiaran Kayangan',
    ),
    MapPoi(
      id: 'poi_road_1',
      name: 'Persiaran Kayangan Flooded Section',
      category: 'RoadClosure',
      lat: 3.0750,
      lng: 101.5200,
      status: 'Closed (Water Level: 0.6m)',
      address: 'Persiaran Kayangan near Stadium interchange',
    ),
  ];

  /// `GET {base}/incidents/pois`.
  Future<List<MapPoi>> fetchPois() async {
    try {
      if (_base.isNotEmpty) {
        final response = await _client
            .get(
              Uri.parse('$_base/incidents/pois'),
              headers: _jsonHeaders,
            )
            .timeout(const Duration(seconds: 4));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          final list = _extractList(decoded)
              .whereType<Map>()
              .map((e) => MapPoi.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (list.isNotEmpty) return list;
        }
      }
    } catch (_) {
      // Fallback below
    }

    return _mockPois;
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['pois'];
      if (data is List) return data;
    }
    return const [];
  }
}
