import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// A place a route should not pass through: a mapped disaster-affected area
/// (circle or polygon) or a buffer around a serious active incident.
class HazardZone {
  const HazardZone({
    required this.id,
    required this.name,
    required this.severity,
    this.center,
    this.radiusMeters,
    this.polygon = const [],
  });

  final String id;
  final String name;
  final String severity; // Critical | High | Medium | Low

  final LatLng? center;
  final double? radiusMeters;
  final List<LatLng> polygon;

  static const _distance = Distance();

  bool get isPolygon => polygon.length >= 3;

  bool contains(LatLng p) {
    if (isPolygon) return _inPolygon(p, polygon);
    if (center == null || radiusMeters == null) return false;
    return _distance.as(LengthUnit.Meter, p, center!) <= radiusMeters!;
  }

  /// Centre of the zone (polygon vertex average for polygons).
  LatLng get centroid {
    if (!isPolygon) return center!;
    var lat = 0.0, lng = 0.0;
    for (final v in polygon) {
      lat += v.latitude;
      lng += v.longitude;
    }
    return LatLng(lat / polygon.length, lng / polygon.length);
  }

  /// Distance from [centroid] to the zone's furthest edge.
  double get reachMeters {
    if (!isPolygon) return radiusMeters ?? 0;
    final c = centroid;
    return polygon.map((v) => _distance.as(LengthUnit.Meter, c, v)).reduce(math.max);
  }

  /// Higher is worse; used to rank routes that cannot avoid every zone.
  int get weight => switch (severity.toLowerCase()) {
    'critical' => 4,
    'high' => 3,
    'medium' => 2,
    _ => 1,
  };

  static bool _inPolygon(LatLng p, List<LatLng> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final xi = poly[i].longitude, yi = poly[i].latitude;
      final xj = poly[j].longitude, yj = poly[j].latitude;
      if ((yi > p.latitude) != (yj > p.latitude) &&
          p.longitude < (xj - xi) * (p.latitude - yi) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// Zones the route actually has to avoid: one the user is already standing
/// in (they must leave it) or the destination sits in (it must be entered)
/// can't be avoided, so they are left out of the check.
List<HazardZone> avoidableZones(List<HazardZone> zones, LatLng origin, LatLng destination) => [
  for (final z in zones)
    if (!z.contains(origin) && !z.contains(destination)) z,
];

/// Zones a route passes through. The line is sampled every [stepMeters] so a
/// long straight road segment cannot jump over a small zone.
List<HazardZone> zonesCrossed(
  List<LatLng> route,
  List<HazardZone> zones, {
  double stepMeters = 40,
}) {
  if (route.length < 2 || zones.isEmpty) return const [];
  const distance = Distance();
  final hit = <HazardZone>{};
  for (var i = 0; i < route.length - 1; i++) {
    final a = route[i], b = route[i + 1];
    final len = distance.as(LengthUnit.Meter, a, b);
    final n = math.max(1, (len / stepMeters).ceil());
    for (var k = 0; k <= n; k++) {
      final t = k / n;
      final p = LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
      for (final z in zones) {
        if (!hit.contains(z) && z.contains(p)) hit.add(z);
      }
      if (hit.length == zones.length) return hit.toList();
    }
  }
  return hit.toList();
}

/// Two points beside [zone], one each side of the origin→destination line,
/// far enough out that a road route through them goes around the zone.
List<LatLng> detourWaypoints(HazardZone zone, LatLng origin, LatLng destination) {
  const distance = Distance();
  final heading = distance.bearing(origin, destination);
  final clearance = zone.reachMeters * 1.5 + 400;
  return [
    distance.offset(zone.centroid, clearance, heading + 90),
    distance.offset(zone.centroid, clearance, heading - 90),
  ];
}

/// Total severity of the zones crossed; 0 means the route is clear.
int exposure(List<HazardZone> crossed) => crossed.fold(0, (sum, z) => sum + z.weight);
