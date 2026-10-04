/// An AI-recommended evacuation route rendered as a polyline on the map.
///
/// The [points] form the drawn path; [recommendation] carries a short AI note
/// explaining why this route is advised (e.g. avoids a flooded road).
class EvacuationRoute {
  const EvacuationRoute({
    required this.id,
    required this.name,
    required this.points,
    this.destinationName,
    this.distanceKm,
    this.etaMinutes,
    this.recommendation,
    this.safetyLevel,
    this.generatedAt,
  });

  final String id;
  final String name;
  final List<RoutePoint> points;
  final String? destinationName;
  final double? distanceKm;
  final int? etaMinutes;

  /// AI rationale for recommending this route.
  final String? recommendation;

  /// 'Safe' | 'Caution' | 'Avoid' — informs the polyline colour.
  final String? safetyLevel;

  /// When the recommendation was generated (route timestamp).
  final DateTime? generatedAt;

  factory EvacuationRoute.fromJson(Map<String, dynamic> json) {
    return EvacuationRoute(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      points: _toPoints(json['points'] ?? json['path']),
      destinationName:
          (json['destination_name'] ?? json['destinationName']) as String?,
      distanceKm: _toDouble(json['distance_km'] ?? json['distanceKm']),
      etaMinutes: _toInt(json['eta_minutes'] ?? json['etaMinutes']),
      recommendation: json['recommendation'] as String?,
      safetyLevel: (json['safety_level'] ?? json['safetyLevel']) as String?,
      generatedAt: _toDate(json['generated_at'] ?? json['generatedAt']),
    );
  }

  static DateTime? _toDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  static List<RoutePoint> _toPoints(dynamic value) {
    if (value is List) {
      return value
          .whereType<Map>()
          .map((e) => RoutePoint.fromJson(Map<String, dynamic>.from(e)))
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
}

class RoutePoint {
  const RoutePoint({required this.lat, required this.lng});
  final double lat;
  final double lng;

  factory RoutePoint.fromJson(Map<String, dynamic> json) {
    return RoutePoint(
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
