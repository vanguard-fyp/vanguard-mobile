import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/facility_cache.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_nearby_contact_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';

/// Real-world nearby emergency services.
///
/// Asks the Vanguard backend first (`GET /emergency-contacts/nearby`), which
/// uses the reliable keyed providers (Google Places → Geoapify) and caches
/// results. Only if the backend cannot be reached does it query the public
/// Overpass mirrors directly, which are often overloaded (HTTP 504).
///
/// Queries live map data for hospitals, clinics, police stations, fire
/// stations and pharmacies around a coordinate, returning their real names,
/// phone numbers (where tagged) and distances. No API key required.
///
/// For place-name search it first geocodes the query via Nominatim, then runs
/// the same proximity query around the resolved coordinate.
class OverpassNearbyService implements INearbyContactService {
  OverpassNearbyService({http.Client? client, NominatimSearchService? search})
    : _client = client ?? http.Client(),
      _search = search ?? NominatimSearchService();

  final http.Client _client;
  final NominatimSearchService _search;

  static const List<String> _endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  ];

  static const Map<String, String> _requestHeaders = {
    'User-Agent': 'VanguardDisasterApp/1.0 (malaysia.response@vanguard.local; Flutter)',
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
  };
  static const _radiusMeters =
      10000; // 10 km — wide enough to cover sparse Malaysian urban fringe areas

  // Malaysian OSM data often tags healthcare under 'health_post' or
  // 'healthcare' as well. Evacuation shelters in Malaysia are tagged under
  // 'amenity=shelter', 'amenity=community_centre', 'emergency=evacuation_centre',
  // and 'social_facility=shelter'.
  static const Map<String, String> _amenityCategories = {
    'shelter': 'Shelter',
    'community_centre': 'Shelter',
    'public_hall': 'Shelter',
    'townhall': 'Shelter',
    'hospital': 'Hospital',
    'clinic': 'Clinic',
    'doctors': 'Clinic',
    'health_post': 'Clinic',
    'dentist': 'Clinic',
    'police': 'Police',
    'fire_station': 'Fire & Rescue',
    'pharmacy': 'Pharmacy',
  };

  // OSM healthcare=* tag used in Malaysia alongside amenity=*.
  static const Map<String, String> _healthcareCategories = {
    'hospital': 'Hospital',
    'clinic': 'Clinic',
    'health_post': 'Clinic',
    'pharmacy': 'Pharmacy',
  };

  // OSM emergency=* tags.
  static const Map<String, String> _emergencyCategories = {
    'evacuation_centre': 'Shelter',
    'shelter': 'Shelter',
    'disaster_shelter': 'Shelter',
    'fire_station': 'Fire & Rescue',
  };

  // OSM social_facility=* tags.
  static const Map<String, String> _socialFacilityCategories = {
    'shelter': 'Shelter',
  };

  @override
  Future<List<NearbyContact>> fetchNearby({
    required double lat,
    required double lng,
  }) async {
    final contacts = await _queryAround(lat, lng);
    // Kept for offline AI Assist ("nearest shelter / hospital number").
    if (contacts.isNotEmpty) {
      FacilityCache.save(lat, lng, contacts).ignore();
    }
    return contacts;
  }

  @override
  Future<List<NearbyContact>> searchByPlace(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.reduced,
            timeLimit: Duration(seconds: 8),
          ),
        );
        return await _queryAround(pos.latitude, pos.longitude);
      } catch (_) {
        return const [];
      }
    }
    final results = await _search.search(q, limit: 1);
    if (results.isEmpty) return const [];
    final loc = results.first.location;
    return _queryAround(loc.latitude, loc.longitude);
  }

  Future<List<NearbyContact>> _queryAround(double lat, double lng) async {
    final fromBackend = await _fromBackend(lat, lng);
    if (fromBackend != null && fromBackend.isNotEmpty) return fromBackend;
    return _queryOverpass(lat, lng);
  }

  /// Facilities from the backend's provider chain; null when unreachable.
  Future<List<NearbyContact>?> _fromBackend(double lat, double lng) async {
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      try {
        final token = Supabase.instance.client.auth.currentSession?.accessToken;
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
      } catch (_) {}
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/emergency-contacts/nearby')
          .replace(queryParameters: {
            'lat': '$lat',
            'lng': '$lng',
            'limit': '300',
            'radius_km': '${_radiusMeters / 1000}',
          });
      final res = await _client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => NearbyContact.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.lat != null && c.lng != null)
          .toList();
    } catch (e) {
      debugPrint('Backend facilities lookup failed, using Overpass: $e');
      return null;
    }
  }

  Future<List<NearbyContact>> _queryOverpass(double lat, double lng) async {
    final amenityFilter = _amenityCategories.keys.join('|');
    final healthcareFilter = _healthcareCategories.keys.join('|');
    final emergencyFilter = _emergencyCategories.keys.join('|');
    final socialFilter = _socialFacilityCategories.keys.join('|');

    final query =
        '[out:json][timeout:30];'
        '('
        'node["amenity"~"$amenityFilter"](around:$_radiusMeters,$lat,$lng);'
        'way["amenity"~"$amenityFilter"](around:$_radiusMeters,$lat,$lng);'
        'relation["amenity"~"$amenityFilter"](around:$_radiusMeters,$lat,$lng);'
        'node["healthcare"~"$healthcareFilter"](around:$_radiusMeters,$lat,$lng);'
        'way["healthcare"~"$healthcareFilter"](around:$_radiusMeters,$lat,$lng);'
        'relation["healthcare"~"$healthcareFilter"](around:$_radiusMeters,$lat,$lng);'
        'node["emergency"~"$emergencyFilter"](around:$_radiusMeters,$lat,$lng);'
        'way["emergency"~"$emergencyFilter"](around:$_radiusMeters,$lat,$lng);'
        'relation["emergency"~"$emergencyFilter"](around:$_radiusMeters,$lat,$lng);'
        'node["social_facility"~"$socialFilter"](around:$_radiusMeters,$lat,$lng);'
        'way["social_facility"~"$socialFilter"](around:$_radiusMeters,$lat,$lng);'
        'relation["social_facility"~"$socialFilter"](around:$_radiusMeters,$lat,$lng);'
        ');'
        'out center 250;';

    http.Response? response;
    for (final endpoint in _endpoints) {
      try {
        final res = await _client
            .post(
              Uri.parse(endpoint),
              headers: _requestHeaders,
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 20));

        if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
          response = res;
          break;
        } else {
          debugPrint('Overpass endpoint $endpoint returned HTTP ${res.statusCode}');
        }
      } catch (e) {
        debugPrint('Overpass endpoint $endpoint failed: $e');
      }
    }

    if (response == null) {
      debugPrint('All Overpass endpoints failed, returning empty facility list.');
      return const [];
    }

    final decoded = jsonDecode(response.body);
    final elements = decoded is Map ? decoded['elements'] : null;
    if (elements is! List) return const [];

    final seen = <String>{};
    final contacts = <NearbyContact>[];

    for (final el in elements) {
      if (el is! Map) continue;
      final tags = el['tags'];
      if (tags is! Map) continue;

      // Resolve category across emergency, social_facility, amenity, and healthcare.
      final emergency = (tags['emergency'] ?? '').toString();
      final socialFacility = (tags['social_facility'] ?? '').toString();
      final amenity = (tags['amenity'] ?? '').toString();
      final healthcare = (tags['healthcare'] ?? '').toString();

      final category =
          _emergencyCategories[emergency] ??
          _socialFacilityCategories[socialFacility] ??
          _amenityCategories[amenity] ??
          _healthcareCategories[healthcare] ??
          'Emergency Service';

      // Skip unrecognised tags that slipped through.
      if (category == 'Emergency Service' &&
          amenity.isEmpty &&
          healthcare.isEmpty &&
          emergency.isEmpty &&
          socialFacility.isEmpty) {
        continue;
      }

      final name =
          (tags['name'] ?? tags['name:en'] ?? tags['operator'] ?? category)
              .toString()
              .trim();
      if (name.isEmpty) continue;

      // De-duplicate by name+category (OSM sometimes returns both node & way
      // for the same physical building).
      final dedupeKey = '$name|$category';
      if (!seen.add(dedupeKey)) continue;

      // Collect phone — Malaysian OSM uses several conventions.
      final phone = [
        tags['phone'],
        tags['contact:phone'],
        tags['emergency:phone'],
        tags['phone:my'],
      ].whereType<String>().firstWhere((p) => p.isNotEmpty, orElse: () => '');

      double? elLat = _toD(el['lat']);
      double? elLng = _toD(el['lon']);
      if ((elLat == null || elLng == null) && el['center'] is Map) {
        elLat = _toD(el['center']['lat']);
        elLng = _toD(el['center']['lon']);
      }

      // Build a human-readable place string from Malaysian address tags.
      final place = [
        tags['addr:suburb'] ?? tags['addr:neighbourhood'],
        tags['addr:city'] ?? tags['addr:town'],
        tags['addr:state'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(', ');

      final distanceKm = (elLat != null && elLng != null)
          ? _haversineKm(lat, lng, elLat, elLng)
          : null;

      // Extract opening hours and website from OSM tags.
      final openingHours =
          (tags['opening_hours'] ?? tags['opening_hours:covid19'])
              ?.toString()
              .trim();
      final website = [
        tags['website'],
        tags['contact:website'],
        tags['url'],
      ].whereType<String>().firstWhere((w) => w.isNotEmpty, orElse: () => '');

      contacts.add(
        NearbyContact(
          id: '${el['type']}/${el['id']}',
          name: name,
          phoneNumber: phone,
          category: category,
          place: place.isEmpty ? 'Nearby' : place,
          lat: elLat,
          lng: elLng,
          distanceKm: distanceKm,
          openingHours: openingHours?.isNotEmpty == true ? openingHours : null,
          website: website.isNotEmpty ? website : null,
        ),
      );
    }

    // Sort: entries with phone first (most useful), then nearest first.
    contacts.sort((a, b) {
      final aHasPhone = a.phoneNumber.isNotEmpty ? 0 : 1;
      final bHasPhone = b.phoneNumber.isNotEmpty ? 0 : 1;
      if (aHasPhone != bHasPhone) return aHasPhone.compareTo(bHasPhone);
      final da = a.distanceKm ?? double.infinity;
      final db = b.distanceKm ?? double.infinity;
      return da.compareTo(db);
    });

    return contacts;
  }

  static double? _toD(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    double toRad(double d) => d * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLon = toRad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.asin(math.sqrt(a));
  }
}
