import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';

/// The last nearby facilities fetched online, kept on the device so offline
/// AI Assist can still name the nearest shelter, hospital or police station
/// (with phone numbers) when there is no network.
class FacilitySnapshot {
  const FacilitySnapshot({
    required this.lat,
    required this.lng,
    required this.savedAt,
    required this.facilities,
  });

  /// Where the facilities were looked up — the user's last seen location.
  final double lat;
  final double lng;
  final DateTime savedAt;
  final List<NearbyContact> facilities;

  /// Facilities ordered by distance from ([fromLat], [fromLng]), each with
  /// its [NearbyContact.distanceKm] filled in.
  List<NearbyContact> nearest(double fromLat, double fromLng) {
    final withDistance = [
      for (final f in facilities)
        if (f.lat != null && f.lng != null)
          f.copyWith(distanceKm: _haversineKm(fromLat, fromLng, f.lat!, f.lng!)),
    ]..sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    return withDistance;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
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

class FacilityCache {
  static const _key = 'offline_facilities_v1';
  static const _maxFacilities = 300;

  /// Replaces the snapshot with facilities found around ([lat], [lng]).
  static Future<void> save(
    double lat,
    double lng,
    List<NearbyContact> facilities,
  ) async {
    final located = facilities
        .where((f) => f.lat != null && f.lng != null)
        .take(_maxFacilities)
        .toList();
    if (located.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'lat': lat,
        'lng': lng,
        // Epoch millis: an instant, independent of the phone's timezone.
        'saved_at_ms': DateTime.now().millisecondsSinceEpoch,
        'facilities': [for (final f in located) f.toJson()],
      }),
    );
  }

  static Future<FacilitySnapshot?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return FacilitySnapshot(
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        savedAt: DateTime.fromMillisecondsSinceEpoch(
          (m['saved_at_ms'] as num).toInt(),
        ),
        facilities: [
          for (final f in (m['facilities'] as List).whereType<Map>())
            NearbyContact.fromJson(Map<String, dynamic>.from(f)),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}
