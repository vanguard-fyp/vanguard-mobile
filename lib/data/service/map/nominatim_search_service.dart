import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A single place suggestion returned by the geocoder.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.displayName,
    required this.location,
  });

  final String displayName;
  final LatLng location;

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
      'addressdetails': '0',
      'limit': '$limit',
      if (countryCodes.isNotEmpty) 'countrycodes': countryCodes,
    };
    final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: params);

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
          return PlaceSuggestion(
            displayName: name,
            location: LatLng(lat, lon),
          );
        })
        .whereType<PlaceSuggestion>()
        .toList(growable: false);
  }
}
