import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// A single turn-by-turn manoeuvre along a route.
class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.distanceMeters,
    required this.location,
    required this.modifier,
    required this.maneuverType,
  });

  final String instruction;
  final double distanceMeters;
  final LatLng location; // maneuver point
  final String? modifier; // left | right | straight | slight left …
  final String maneuverType; // turn | depart | arrive | roundabout …

  String get distanceLabel => distanceMeters >= 1000
      ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
      : '${distanceMeters.round()} m';
}

/// The outcome of an OSRM road-routing request (one candidate route).
class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    this.steps = const [],
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<RouteStep> steps;

  String get distanceLabel => distanceMeters >= 1000
      ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
      : '${distanceMeters.toStringAsFixed(0)} m';

  String get etaLabel {
    final mins = (durationSeconds / 60).round();
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h ${m}m';
  }

  /// Estimated clock time of arrival (now + duration).
  String get arrivalLabel {
    final at = DateTime.now()
        .add(Duration(seconds: durationSeconds.round()))
        .myr;
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

/// Real-world road routing using the open-source OSRM engine.
///
/// Uses the public OSRM demo server by default (no API key required), which
/// keeps the app fully open source. Point a self-hosted OSRM instance at
/// [baseUrl] for production traffic and offline resilience.
class OsrmRoutingService {
  OsrmRoutingService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? 'https://router.project-osrm.org';

  final http.Client _client;
  final String _baseUrl;

  /// Requests driving route candidates from [origin] to [destination]
  /// following real roads, with turn-by-turn [RouteStep]s and up to a few
  /// alternatives so the caller can offer the best route. The first entry is
  /// OSRM's recommended route. Returns an empty list on failure.
  ///
  /// [via] forces the route through those points in order (used to detour
  /// around a hazard zone). OSRM offers alternatives only without [via].
  Future<List<RouteResult>> routes({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> via = const [],
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final coords = [origin, ...via, destination]
        .map((p) => '${p.longitude},${p.latitude}')
        .join(';');
    final uri = Uri.parse(
      '$_baseUrl/route/v1/driving/$coords'
      '?overview=full&geometries=geojson&steps=true'
      '&alternatives=${via.isEmpty}',
    );

    final response = await _client.get(uri).timeout(timeout);
    if (response.statusCode != 200) return const [];

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = data['routes'];
    if (routes is! List || routes.isEmpty) return const [];

    return routes
        .whereType<Map>()
        .map((r) => _parseRoute(Map<String, dynamic>.from(r)))
        .whereType<RouteResult>()
        .toList(growable: false);
  }

  /// Convenience: the single recommended route (or null).
  Future<RouteResult?> route({
    required LatLng origin,
    required LatLng destination,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final all = await routes(
      origin: origin,
      destination: destination,
      timeout: timeout,
    );
    return all.isEmpty ? null : all.first;
  }

  RouteResult? _parseRoute(Map<String, dynamic> route) {
    final geometry = route['geometry'] as Map<String, dynamic>?;
    final coordsList = geometry?['coordinates'];
    if (coordsList is! List || coordsList.isEmpty) return null;

    final points = coordsList
        .whereType<List>()
        .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
        .toList(growable: false);

    final steps = <RouteStep>[];
    final legs = route['legs'];
    if (legs is List) {
      final legList = legs.whereType<Map>().toList();
      for (var li = 0; li < legList.length; li++) {
        final legSteps = legList[li]['steps'];
        if (legSteps is! List) continue;
        for (final s in legSteps.whereType<Map>()) {
          final maneuver = (s['maneuver'] as Map?)?.cast<String, dynamic>();
          final loc = maneuver?['location'];
          final type = (maneuver?['type'] ?? 'turn').toString();
          // A detour waypoint splits the trip into legs; its "arrive" and the
          // next leg's "depart" are not real manoeuvres for the driver.
          if ((type == 'arrive' && li < legList.length - 1) ||
              (type == 'depart' && li > 0)) {
            continue;
          }
          final modifier = maneuver?['modifier']?.toString();
          final name = (s['name'] ?? '').toString();
          final dist = (s['distance'] as num?)?.toDouble() ?? 0;
          LatLng point;
          if (loc is List && loc.length >= 2) {
            point = LatLng(
              (loc[1] as num).toDouble(),
              (loc[0] as num).toDouble(),
            );
          } else {
            point = points.first;
          }
          steps.add(
            RouteStep(
              instruction: _instructionFor(type, modifier, name),
              distanceMeters: dist,
              location: point,
              modifier: modifier,
              maneuverType: type,
            ),
          );
        }
      }
    }

    return RouteResult(
      points: points,
      distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
      steps: steps,
    );
  }

  /// Builds a human-readable instruction from OSRM maneuver fields.
  String _instructionFor(String type, String? modifier, String road) {
    final onRoad = road.isNotEmpty ? ' onto $road' : '';
    switch (type) {
      case 'depart':
        return road.isNotEmpty ? 'Head out on $road' : 'Start';
      case 'arrive':
        return 'Arrive at your destination';
      case 'roundabout':
      case 'rotary':
        return 'Take the roundabout$onRoad';
      case 'merge':
        return 'Merge$onRoad';
      case 'fork':
        return 'Keep ${modifier ?? 'straight'}$onRoad';
      case 'end of road':
        return 'Turn ${modifier ?? ''}$onRoad'.trim();
      case 'continue':
        return road.isNotEmpty ? 'Continue on $road' : 'Continue straight';
      default:
        final dir = switch (modifier) {
          'left' => 'Turn left',
          'right' => 'Turn right',
          'slight left' => 'Slight left',
          'slight right' => 'Slight right',
          'sharp left' => 'Sharp left',
          'sharp right' => 'Sharp right',
          'straight' => 'Continue straight',
          'uturn' => 'Make a U-turn',
          _ => 'Continue',
        };
        return '$dir$onRoad';
    }
  }
}
