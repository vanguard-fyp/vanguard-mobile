/// An AI early warning: a hazard the backend's prediction scan expects in a
/// district, from GDACS, JPS river gauges, rainfall and air-quality data.
/// Advisory only — not a confirmed, reported incident.
class HazardPrediction {
  const HazardPrediction({
    required this.id,
    required this.hazardType,
    required this.state,
    required this.district,
    this.lat,
    this.lng,
    this.withinHours,
    this.confidence,
    this.advisory,
    this.generatedAt,
    this.observed = false,
    this.distanceKm,
  });

  final String id;
  final String hazardType;
  final String state;
  final String district;
  final double? lat;
  final double? lng;

  /// Expected within about this many hours; null when not projected.
  final double? withinHours;

  /// 0–100: how strongly the data sources agree.
  final int? confidence;

  /// Plain-language advice written with the prediction (may be null).
  final String? advisory;
  final DateTime? generatedAt;

  /// JPS gauges show the conditions now (an observation, not a forecast).
  final bool observed;

  /// From the user's position, filled in on the phone.
  final double? distanceKm;

  String get place => [district, state].where((s) => s.isNotEmpty).join(', ');

  String get headline =>
      observed ? '$hazardType conditions now' : 'Possible $hazardType';

  String? get timing {
    if (observed) return 'Now · river gauges';
    final h = withinHours;
    if (h == null) return null;
    if (h < 1) return 'Within the hour';
    return 'Within ~${h.round()} h';
  }

  String? get confidenceLabel {
    final c = confidence;
    if (c == null) return null;
    return c >= 75 ? 'High confidence' : c >= 50 ? 'Medium confidence' : 'Low confidence';
  }

  HazardPrediction withDistance(double? km) => HazardPrediction(
    id: id,
    hazardType: hazardType,
    state: state,
    district: district,
    lat: lat,
    lng: lng,
    withinHours: withinHours,
    confidence: confidence,
    advisory: advisory,
    generatedAt: generatedAt,
    observed: observed,
    distanceKm: km,
  );

  factory HazardPrediction.fromJson(Map<String, dynamic> json) {
    double? d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
    final rawConfidence = d(json['confidence']);
    final advisory = json['advisory']?.toString().trim();
    return HazardPrediction(
      id: (json['id'] ?? '').toString(),
      hazardType: (json['hazard_type'] ?? 'Hazard').toString(),
      state: (json['state'] ?? '').toString(),
      district: (json['district'] ?? '').toString(),
      lat: d(json['lat']),
      lng: d(json['lng']),
      withinHours: d(json['projected_within_hours']),
      confidence: rawConfidence?.round(),
      advisory: (advisory == null || advisory.isEmpty) ? null : advisory,
      // The backend writes MYR (+08:00); parsing keeps the exact instant.
      generatedAt: DateTime.tryParse(json['generated_at']?.toString() ?? ''),
      observed: json['observed'] == true,
    );
  }
}
