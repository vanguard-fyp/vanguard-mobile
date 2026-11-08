import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';

Position _position(double lat) => Position(
  latitude: lat,
  longitude: 102.24,
  timestamp: DateTime.utc(2026, 11, 5),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _FakeGeolocator extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission afterRequest = LocationPermission.whileInUse;
  Future<Position> Function() current = () async => _position(6.1);
  Position? lastKnown;
  int permissionRequests = 0;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return afterRequest;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      current();

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnown;
}

void main() {
  late _FakeGeolocator geolocator;
  final location = LocationService();

  setUp(() {
    geolocator = _FakeGeolocator();
    GeolocatorPlatform.instance = geolocator;
  });

  test('uses a fresh fix when there is one', () async {
    geolocator.lastKnown = _position(1);
    expect((await location.locateForSos())!.latitude, 6.1);
  });

  test('a slow fix falls back to the last known position', () async {
    geolocator.current = () => Future.delayed(
      const Duration(milliseconds: 200),
      () => _position(6.1),
    );
    geolocator.lastKnown = _position(5.5);
    final position = await location.locateForSos(
      wait: const Duration(milliseconds: 5),
    );
    expect(position!.latitude, 5.5);
  });

  test('Location being off falls back to the last known position', () async {
    geolocator.current = () async => throw const LocationServiceDisabledException();
    geolocator.lastKnown = _position(5.5);
    expect((await location.locateForSos())!.latitude, 5.5);
  });

  test('never invents a position when there is none', () async {
    geolocator.current = () async => throw const LocationServiceDisabledException();
    expect(await location.locateForSos(), isNull);
  });

  test('asks for permission, and respects a refusal', () async {
    geolocator
      ..permission = LocationPermission.denied
      ..afterRequest = LocationPermission.denied
      ..lastKnown = _position(5.5);
    expect(await location.locateForSos(), isNull);
    expect(geolocator.permissionRequests, 1);

    geolocator.afterRequest = LocationPermission.whileInUse;
    expect((await location.locateForSos())!.latitude, 6.1);
  });
}
