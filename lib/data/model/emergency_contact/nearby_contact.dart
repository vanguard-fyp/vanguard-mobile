/// A location-tagged emergency contact / hotline from the directory.
///
/// Distinct from the user's personal [EmergencyContact]s: these are public
/// services (hospitals, fire & rescue stations, police, disaster relief
/// hotlines) associated with a place and, where available, coordinates so the
/// list can be ordered by proximity to the user.
class NearbyContact {
  const NearbyContact({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.category,
    required this.place,
    this.lat,
    this.lng,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String phoneNumber;

  /// e.g. 'Hospital' | 'Fire & Rescue' | 'Police' | 'Disaster Relief'.
  final String category;

  /// Human-readable location, e.g. 'Shah Alam, Selangor'.
  final String place;

  final double? lat;
  final double? lng;

  /// Distance from the user's position in km, when computed client-side.
  final double? distanceKm;

  factory NearbyContact.fromJson(Map<String, dynamic> json) {
    return NearbyContact(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phoneNumber: (json['phone_number'] ?? json['phone'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      place: (json['place'] ?? json['location'] ?? '').toString(),
      lat: _toDouble(json['lat'] ?? json['latitude']),
      lng: _toDouble(json['lng'] ?? json['longitude']),
      distanceKm: _toDouble(json['distance_km']),
    );
  }

  NearbyContact copyWith({double? distanceKm}) {
    return NearbyContact(
      id: id,
      name: name,
      phoneNumber: phoneNumber,
      category: category,
      place: place,
      lat: lat,
      lng: lng,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}
