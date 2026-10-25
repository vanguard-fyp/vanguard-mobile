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
    this.openingHours,
    this.website,
  });

  final String id;
  final String name;
  final String phoneNumber;

  /// e.g. 'Hospital' | 'Clinic' | 'Pharmacy' | 'Fire & Rescue' | 'Police'.
  final String category;

  /// Human-readable location, e.g. 'Shah Alam, Selangor'.
  final String place;

  final double? lat;
  final double? lng;

  /// Distance from the user's position in km, when computed client-side.
  final double? distanceKm;

  /// OSM opening_hours tag, e.g. 'Mo-Fr 08:00-17:00'.
  final String? openingHours;

  /// OSM website or contact:website tag.
  final String? website;

  /// Returns the corresponding Map layer key for this facility.
  String get layerKey {
    switch (category.toLowerCase().trim()) {
      case 'shelter':
        return 'OsmShelter';
      case 'hospital':
        return 'OsmHospital';
      case 'clinic':
        return 'OsmClinic';
      case 'pharmacy':
        return 'OsmPharmacy';
      case 'fire & rescue':
      case 'fire station':
        return 'OsmFireStation';
      case 'police':
      case 'police station':
        return 'OsmPolice';
      default:
        return 'OsmShelter';
    }
  }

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
      openingHours: json['opening_hours']?.toString(),
      website: json['website']?.toString(),
    );
  }

  /// Inverse of [NearbyContact.fromJson] (used by the offline facility cache).
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone_number': phoneNumber,
    'category': category,
    'place': place,
    'lat': ?lat,
    'lng': ?lng,
    'opening_hours': ?openingHours,
    'website': ?website,
  };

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
      openingHours: openingHours,
      website: website,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}
