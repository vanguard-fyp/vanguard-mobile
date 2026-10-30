/// A geographic disaster-affected zone rendered on the map.
///
/// Supports either an explicit [polygon] boundary or, when only an approximate
/// impact radius is known, a [centerLat]/[centerLng] + [radiusMeters] circle.
/// Colour is derived from [severity].
class AffectedArea {
  const AffectedArea({
    required this.id,
    required this.name,
    required this.disasterType,
    required this.severity,
    this.polygon = const [],
    this.centerLat,
    this.centerLng,
    this.radiusMeters,
    this.description,
    this.affectedPopulation,
    this.updatedAt,
    this.populationState = 'unknown',
  });

  final String id;
  final String name;
  final String disasterType; // Flood | Landslide | Storm | …
  final String severity; // Critical | High | Medium | Low

  /// Boundary points (may be empty when a circle is used instead).
  final List<AreaPoint> polygon;

  final double? centerLat;
  final double? centerLng;
  final double? radiusMeters;

  final String? description;
  final int? affectedPopulation;
  final String populationState;
  final DateTime? updatedAt;

  bool get isCircle =>
      polygon.isEmpty && centerLat != null && centerLng != null;

  factory AffectedArea.fromJson(Map<String, dynamic> json) {
    return AffectedArea(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      disasterType: (json['disaster_type'] ?? json['type'] ?? '').toString(),
      severity: (json['severity'] ?? '').toString(),
      polygon: _toPolygon(json['polygon'] ?? json['boundary']),
      centerLat: _toDouble(json['center_lat'] ?? json['lat']),
      centerLng: _toDouble(json['center_lng'] ?? json['lng']),
      radiusMeters: _toDouble(json['radius_meters'] ?? json['radius']),
      description: json['description'] as String?,
      affectedPopulation: _toInt(json['affected_population']),
      populationState:
          (json['field_verification'] is Map
                  ? json['field_verification']['affected_population']
                  : null)
              ?.toString() ??
          (json['affected_population'] == null ? 'unknown' : 'reported'),
      updatedAt: _toDateTime(json['updated_at']),
    );
  }

  static List<AreaPoint> _toPolygon(dynamic value) {
    if (value is List) {
      return value
          .whereType<Map>()
          .map((e) => AreaPoint.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }
}

class AreaPoint {
  const AreaPoint({required this.lat, required this.lng});
  final double lat;
  final double lng;

  factory AreaPoint.fromJson(Map<String, dynamic> json) {
    return AreaPoint(
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
