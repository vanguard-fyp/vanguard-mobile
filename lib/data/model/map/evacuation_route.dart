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
    this.category,
    this.capacityLeft,
    this.score,
    this.reasons = const [],
    this.aiRanked = false,
    this.kind,
    this.address,
    this.phone,
    this.safetyReasons = const [],
    this.source,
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

  /// Destination type from the AI planner ('Shelter' | 'Hospital').
  final String? category;

  /// Places left at the destination, when reported.
  final int? capacityLeft;

  /// AI planner suitability score (0-100, higher is better).
  final int? score;

  /// Plain-language reasons behind the ranking (travel time, space, hazards).
  final List<String> reasons;

  /// True when this came from the personal AI planner (ranked for the user)
  /// rather than the shared evacuation-routes layer.
  final bool aiRanked;

  /// Plain-language place type, e.g. 'Evacuation centre', 'Community hall',
  /// 'Hospital', 'Clinic', 'Pharmacy'.
  final String? kind;

  final String? address;
  final String? phone;

  /// Why the route got its [safetyLevel] (hazard zones crossed, distance to a
  /// zone, trip length, capacity, …).
  final List<String> safetyReasons;

  /// Where the place data came from (e.g. 'Google', 'OpenStreetMap'); shown
  /// as attribution, which the providers' terms require.
  final String? source;

  /// Builds a route from one ranked option of `POST /agents/evacuation/route`.
  /// OSRM points arrive as `[lng, lat]`; the destination is appended so the
  /// last point is always the shelter itself.
  factory EvacuationRoute.fromAgentOption(
    Map<String, dynamic> json, {
    String? recommendation,
  }) {
    final points = <RoutePoint>[];
    for (final p in (json['points'] as List? ?? const [])) {
      if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
        points.add(
          RoutePoint(lat: (p[1] as num).toDouble(), lng: (p[0] as num).toDouble()),
        );
      }
    }
    final destLat = _toDouble(json['dest_lat']);
    final destLng = _toDouble(json['dest_lng']);
    if (destLat != null && destLng != null) {
      points.add(RoutePoint(lat: destLat, lng: destLng));
    }
    final name = (json['destination_name'] ?? 'Evacuation centre').toString();
    return EvacuationRoute(
      id: 'ai-${json['destination_ref'] ?? json['destination_poi_id'] ?? name}',
      name: 'To $name',
      points: points,
      destinationName: name,
      distanceKm: _toDouble(json['distance_km']),
      etaMinutes: _toInt(json['eta_minutes']),
      recommendation: recommendation,
      safetyLevel: json['safety_level'] as String?,
      generatedAt: DateTime.now(),
      category: json['category'] as String?,
      capacityLeft: _toInt(json['capacity_left']),
      score: _toInt(json['score']),
      reasons: (json['reasons'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      aiRanked: true,
      kind: json['kind'] as String?,
      address: json['address'] as String?,
      phone: json['phone'] as String?,
      safetyReasons: (json['safety_reasons'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      source: json['source'] as String?,
    );
  }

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
