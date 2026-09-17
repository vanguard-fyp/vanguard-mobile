import 'dart:math' as math;

import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_nearby_contact_service.dart';

/// Offline, deterministic mock for [INearbyContactService].
///
/// Holds a small directory of Malaysian emergency services with coordinates so
/// proximity ordering and place search can be exercised before the Vanguard API
/// implements `/emergency-contacts/nearby`. Swap for [NearbyContactService]
/// via `APP_DATA_MODE=api`.
class MockNearbyContactService implements INearbyContactService {
  static final List<NearbyContact> _directory = [
    const NearbyContact(
      id: 'n1',
      name: 'Hospital Shah Alam',
      phoneNumber: '+60355145000',
      category: 'Hospital',
      place: 'Shah Alam, Selangor',
      lat: 3.0733,
      lng: 101.5185,
    ),
    const NearbyContact(
      id: 'n2',
      name: 'Balai Bomba Shah Alam',
      phoneNumber: '994',
      category: 'Fire & Rescue',
      place: 'Shah Alam, Selangor',
      lat: 3.0851,
      lng: 101.5321,
    ),
    const NearbyContact(
      id: 'n3',
      name: 'Ibu Pejabat Polis Daerah Petaling Jaya',
      phoneNumber: '+60379662222',
      category: 'Police',
      place: 'Petaling Jaya, Selangor',
      lat: 3.1073,
      lng: 101.6067,
    ),
    const NearbyContact(
      id: 'n4',
      name: 'Hospital Kuala Lumpur',
      phoneNumber: '+60326155555',
      category: 'Hospital',
      place: 'Kuala Lumpur',
      lat: 3.1720,
      lng: 101.7009,
    ),
    const NearbyContact(
      id: 'n5',
      name: 'NADMA Disaster Relief Hotline',
      phoneNumber: '1-800-88-2987',
      category: 'Disaster Relief',
      place: 'Nationwide',
      lat: 3.1390,
      lng: 101.6869,
    ),
    const NearbyContact(
      id: 'n6',
      name: 'Hospital Sultanah Aminah',
      phoneNumber: '+60072257000',
      category: 'Hospital',
      place: 'Johor Bahru, Johor',
      lat: 1.4655,
      lng: 103.7578,
    ),
    const NearbyContact(
      id: 'n7',
      name: 'Balai Bomba Johor Bahru',
      phoneNumber: '994',
      category: 'Fire & Rescue',
      place: 'Johor Bahru, Johor',
      lat: 1.4854,
      lng: 103.7618,
    ),
    const NearbyContact(
      id: 'n8',
      name: 'Hospital Pulau Pinang',
      phoneNumber: '+60042225333',
      category: 'Hospital',
      place: 'George Town, Penang',
      lat: 5.4141,
      lng: 100.3288,
    ),
  ];

  @override
  Future<List<NearbyContact>> fetchNearby({
    required double lat,
    required double lng,
  }) async {
    await Future.delayed(const Duration(milliseconds: 400));
    final withDistance = _directory
        .map(
          (c) => c.copyWith(
            distanceKm: (c.lat != null && c.lng != null)
                ? _haversineKm(lat, lng, c.lat!, c.lng!)
                : null,
          ),
        )
        .toList()
      ..sort((a, b) {
        final da = a.distanceKm ?? double.infinity;
        final db = b.distanceKm ?? double.infinity;
        return da.compareTo(db);
      });
    return withDistance;
  }

  @override
  Future<List<NearbyContact>> searchByPlace(String query) async {
    await Future.delayed(const Duration(milliseconds: 400));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return List.of(_directory);
    return _directory
        .where(
          (c) =>
              c.place.toLowerCase().contains(q) ||
              c.name.toLowerCase().contains(q) ||
              c.category.toLowerCase().contains(q),
        )
        .toList();
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _deg2rad(double deg) => deg * (math.pi / 180.0);
}
