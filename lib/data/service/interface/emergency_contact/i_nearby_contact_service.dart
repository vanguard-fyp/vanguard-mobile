import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';

/// Provides a directory of location-tagged emergency contacts / hotlines.
///
/// Implemented by [NearbyContactService] (Vanguard API).
abstract interface class INearbyContactService {
  /// Returns emergency contacts near the given coordinates (nearest first).
  Future<List<NearbyContact>> fetchNearby({
    required double lat,
    required double lng,
  });

  /// Returns emergency contacts for a searched place name / region.
  Future<List<NearbyContact>> searchByPlace(String query);
}
