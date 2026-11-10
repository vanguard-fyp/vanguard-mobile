import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:vanguard_mobile/data/service/map/osrm_routing_service.dart';

Map<String, dynamic> _step(String type, List<double> loc, [String name = '']) => {
  'maneuver': {'type': type, 'location': loc},
  'name': name,
  'distance': 100,
};

void main() {
  test('via waypoint is sent, alternatives off, waypoint arrive/depart skipped', () async {
    late Uri requested;
    final client = MockClient((req) async {
      requested = req.url;
      return http.Response(
        jsonEncode({
          'routes': [
            {
              'distance': 5000,
              'duration': 600,
              'geometry': {
                'coordinates': [
                  [102.20, 6.10],
                  [102.25, 6.13],
                  [102.30, 6.10],
                ],
              },
              'legs': [
                {
                  'steps': [
                    _step('depart', [102.20, 6.10], 'Jalan A'),
                    _step('arrive', [102.25, 6.13]),
                  ],
                },
                {
                  'steps': [
                    _step('depart', [102.25, 6.13]),
                    _step('turn', [102.27, 6.12], 'Jalan B'),
                    _step('arrive', [102.30, 6.10]),
                  ],
                },
              ],
            },
          ],
        }),
        200,
      );
    });

    final routes = await OsrmRoutingService(client: client).routes(
      origin: const LatLng(6.10, 102.20),
      destination: const LatLng(6.10, 102.30),
      via: const [LatLng(6.13, 102.25)],
    );

    expect(requested.path, contains('102.2,6.1;102.25,6.13;102.3,6.1'));
    expect(requested.queryParameters['alternatives'], 'false');
    expect(routes.single.steps.map((s) => s.maneuverType), ['depart', 'turn', 'arrive']);
  });

  test('without via, alternatives are requested', () async {
    late Uri requested;
    final client = MockClient((req) async {
      requested = req.url;
      return http.Response(jsonEncode({'routes': []}), 200);
    });
    await OsrmRoutingService(client: client).routes(
      origin: const LatLng(6.10, 102.20),
      destination: const LatLng(6.10, 102.30),
    );
    expect(requested.queryParameters['alternatives'], 'true');
  });
}
