import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vanguard_mobile/core/utils/route_hazard.dart';

void main() {
  const distance = Distance();
  // A 1 km flood circle sitting on the straight road between A and B.
  const origin = LatLng(6.10, 102.20);
  const destination = LatLng(6.10, 102.30);
  const flood = HazardZone(
    id: 'f1',
    name: 'Kota Bharu flood',
    severity: 'High',
    center: LatLng(6.10, 102.25),
    radiusMeters: 1000,
  );
  final square = HazardZone(
    id: 'p1',
    name: 'Landslide zone',
    severity: 'Critical',
    polygon: const [
      LatLng(6.20, 102.20),
      LatLng(6.20, 102.22),
      LatLng(6.22, 102.22),
      LatLng(6.22, 102.20),
    ],
  );

  test('a road through the circle is flagged', () {
    expect(zonesCrossed(const [origin, destination], [flood]), [flood]);
  });

  test('a long segment is sampled, so it cannot jump over the zone', () {
    // Only the two endpoints are outside; the middle is inside.
    expect(zonesCrossed(const [origin, destination], [flood], stepMeters: 40), isNotEmpty);
  });

  test('a road around the circle is clear', () {
    const around = [origin, LatLng(6.13, 102.25), destination];
    expect(zonesCrossed(around, [flood]), isEmpty);
  });

  test('polygon zones are detected', () {
    expect(zonesCrossed(const [LatLng(6.21, 102.19), LatLng(6.21, 102.23)], [square]), [square]);
    expect(zonesCrossed(const [LatLng(6.25, 102.19), LatLng(6.25, 102.23)], [square]), isEmpty);
  });

  test('zones holding the origin or destination are not avoidable', () {
    const inside = LatLng(6.10, 102.251);
    expect(avoidableZones([flood], origin, inside), isEmpty);
    expect(avoidableZones([flood], inside, destination), isEmpty);
    expect(avoidableZones([flood], origin, destination), [flood]);
  });

  test('detour waypoints sit outside the zone on both sides', () {
    final wps = detourWaypoints(flood, origin, destination);
    expect(wps, hasLength(2));
    for (final w in wps) {
      expect(flood.contains(w), isFalse);
      expect(distance.as(LengthUnit.Meter, w, flood.center!), greaterThan(1500));
    }
    // One north of the road, one south.
    expect((wps[0].latitude - 6.10).sign, isNot((wps[1].latitude - 6.10).sign));
  });

  test('exposure ranks critical above high above clear', () {
    expect(exposure(const []), 0);
    expect(exposure([square]), greaterThan(exposure(const [flood])));
  });
}
