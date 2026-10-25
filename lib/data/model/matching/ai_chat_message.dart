class AIChatMessage {
  final String role; // 'user' | 'assistant'
  final String content;

  /// Real nearby places the AI suggested with this reply (best first).
  final List<AICallPlace> places;

  /// True when the reply was generated on the phone (no server reachable).
  final bool onDevice;

  /// Guide sections an on-device reply was grounded on, e.g. "Flood · During".
  final List<String> sources;

  AIChatMessage({
    required this.role,
    required this.content,
    this.places = const [],
    this.onDevice = false,
    this.sources = const [],
  });

  AIChatMessage copyWith({String? content}) => AIChatMessage(
    role: role,
    content: content ?? this.content,
    places: places,
    onDevice: onDevice,
    sources: sources,
  );

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
      };
}

/// A nearby place returned by the backend call agent (from real places data,
/// never written by the model).
class AICallPlace {
  const AICallPlace({
    required this.name,
    required this.lat,
    required this.lng,
    this.category,
    this.address,
    this.phone,
    this.distanceKm,
    this.etaMinutes,
    this.safetyLevel,
    this.safetyNote,
  });

  final String name;
  final double lat;
  final double lng;
  final String? category;
  final String? address;
  final String? phone;
  final double? distanceKm;

  /// Road travel time; null when only the straight-line distance is known.
  final int? etaMinutes;
  final String? safetyLevel; // Safe | Caution
  final String? safetyNote;

  static AICallPlace? fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    final name = json['name']?.toString();
    if (lat == null || lng == null || name == null || name.isEmpty) {
      return null;
    }
    return AICallPlace(
      name: name,
      lat: lat,
      lng: lng,
      category: json['category']?.toString(),
      address: json['address']?.toString(),
      phone: json['phone']?.toString(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      etaMinutes: (json['eta_minutes'] as num?)?.toInt(),
      safetyLevel: json['safety_level']?.toString(),
      safetyNote: json['safety_note']?.toString(),
    );
  }
}
