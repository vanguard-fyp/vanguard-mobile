import 'package:latlong2/latlong.dart';

/// A point the Map tab should centre on and pin when opened from elsewhere
/// (incident detail, GDACS detail, AI-suggested places).
///
/// Carried through the `/map` route as query parameters so the in-app map —
/// with its hazard overlays and evacuation routes — is used instead of
/// handing the user off to an external maps app.
class MapFocus {
  const MapFocus({required this.point, required this.name, this.route = false});

  final LatLng point;
  final String name;

  /// When true the map also draws a road route from the user's location.
  final bool route;

  /// The `/map` location that opens the Map tab focused on this point.
  String toLocation() => Uri(
    path: '/map',
    queryParameters: {
      'lat': point.latitude.toString(),
      'lng': point.longitude.toString(),
      'name': name,
      if (route) 'route': '1',
    },
  ).toString();

  /// Parses the query parameters written by [toLocation]; null when absent
  /// or malformed (e.g. the plain bottom-nav `/map`).
  static MapFocus? fromQuery(Map<String, String> query) {
    final lat = double.tryParse(query['lat'] ?? '');
    final lng = double.tryParse(query['lng'] ?? '');
    if (lat == null || lng == null) return null;
    return MapFocus(
      point: LatLng(lat, lng),
      name: query['name'] ?? 'Location',
      route: query['route'] == '1',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MapFocus &&
      other.point == point &&
      other.name == name &&
      other.route == route;

  @override
  int get hashCode => Object.hash(point, name, route);
}
