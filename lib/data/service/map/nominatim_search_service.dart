import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A single place suggestion returned by the geocoder.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.displayName,
    required this.location,
    this.district,
    this.postcode,
    this.state,
  });

  final String displayName;
  final LatLng location;
  final String? district;
  final String? postcode;
  final String? state;

  /// A short primary label (first comma-separated segment).
  String get primary => displayName.split(',').first.trim();

  /// The remainder of the address after the primary label.
  String get secondary {
    final parts = displayName.split(',');
    if (parts.length <= 1) return '';
    return parts.sublist(1).join(',').trim();
  }
}

/// Open-source place search + autocomplete via OpenStreetMap's Nominatim.
///
/// No API key required. Nominatim's usage policy asks for a descriptive
/// User-Agent and light request rates, so callers should debounce queries.
class NominatimSearchService {
  NominatimSearchService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? 'https://nominatim.openstreetmap.org';

  final http.Client _client;
  final String _baseUrl;

  /// Returns up to [limit] matching places for the free-text [query].
  ///
  /// [countryCodes] biases/limits results (defaults to Malaysia). Pass an
  /// empty string to search worldwide.
  Future<List<PlaceSuggestion>> search(
    String query, {
    int limit = 6,
    String countryCodes = 'my',
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final q = query.trim();
    if (q.length < 3) return const [];

    final params = {
      'q': q,
      'format': 'jsonv2',
      'addressdetails': '1',
      'limit': '$limit',
      if (countryCodes.isNotEmpty) 'countrycodes': countryCodes,
    };
    final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: params);

    try {
      final response = await _client.get(
        uri,
        headers: const {'User-Agent': 'VanguardDisasterApp/1.0 (mobile)'},
      ).timeout(timeout);

      if (response.statusCode != 200) return const [];

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];

      return decoded
          .whereType<Map>()
          .map((e) {
            final lat = double.tryParse('${e['lat']}');
            final lon = double.tryParse('${e['lon']}');
            final name = (e['display_name'] ?? '').toString();
            if (lat == null || lon == null || name.isEmpty) return null;

            final addr = (e['address'] is Map)
                ? Map<String, dynamic>.from(e['address'] as Map)
                : <String, dynamic>{};
            final postcode = (addr['postcode']?.toString() ??
                    RegExp(r'\b\d{5}\b').firstMatch(name)?.group(0))
                ?.trim();
            final district = (addr['district'] ??
                    addr['city_district'] ??
                    addr['suburb'] ??
                    addr['county'] ??
                    addr['city'])
                ?.toString()
                .trim();
            final state = (addr['state'] ?? addr['state_district'])
                ?.toString()
                .trim();

            return PlaceSuggestion(
              displayName: name,
              location: LatLng(lat, lon),
              district: district,
              postcode: postcode,
              state: state,
            );
          })
          .whereType<PlaceSuggestion>()
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Reverse geocodes [lat, lon] to extract a formatted address with postcode.
  Future<PlaceSuggestion?> reverse(
    double lat,
    double lon, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final params = {
      'lat': '$lat',
      'lon': '$lon',
      'format': 'jsonv2',
      'addressdetails': '1',
    };
    final uri = Uri.parse('$_baseUrl/reverse').replace(queryParameters: params);

    try {
      final response = await _client.get(
        uri,
        headers: const {'User-Agent': 'VanguardDisasterApp/1.0 (mobile)'},
      ).timeout(timeout);

      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;

      final name = (decoded['display_name'] ?? '').toString();
      final addr = (decoded['address'] is Map)
          ? Map<String, dynamic>.from(decoded['address'] as Map)
          : <String, dynamic>{};
      final postcode = (addr['postcode']?.toString() ??
              RegExp(r'\b\d{5}\b').firstMatch(name)?.group(0))
          ?.trim();
      final district = (addr['district'] ??
              addr['city_district'] ??
              addr['suburb'] ??
              addr['county'] ??
              addr['city'])
          ?.toString()
          .trim();
      final state = (addr['state'] ?? addr['state_district'])
          ?.toString()
          .trim();

      return PlaceSuggestion(
        displayName: name,
        location: LatLng(lat, lon),
        district: district,
        postcode: postcode,
        state: state,
      );
    } catch (_) {
      return null;
    }
  }
}
