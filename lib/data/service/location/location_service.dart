import 'dart:io';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// How long an SOS waits for a fix. GPS with no internet can take this long.
  static const sosFixWait = Duration(seconds: 25);
  static const _placeNameWait = Duration(seconds: 5);

  /// The phone's position for an SOS, asking for permission if needed. Falls back
  /// to the last known position, or null if there is none. Works with no internet.
  Future<Position?> locateForSos({Duration wait = sosFixWait}) async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(wait);
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// A readable name for [position], or 'Current Location' when offline.
  Future<String> placeNameFor(Position position) async {
    try {
      final marks = await Geocoding()
          .placemarkFromCoordinates(position.latitude, position.longitude)
          .timeout(_placeNameWait);
      if (marks.isNotEmpty) {
        final p = marks.first;
        final parts = <String>[
          if ((p.subLocality ?? '').isNotEmpty) p.subLocality!,
          if ((p.locality ?? '').isNotEmpty) p.locality!,
          if ((p.administrativeArea ?? '').isNotEmpty) p.administrativeArea!,
        ];
        if (parts.isNotEmpty) return parts.toSet().join(', ');
      }
    } catch (_) {}
    return 'Current Location';
  }

  Future<Position> getCurrentLocation() async {
    // Check permission
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission denied forever');
    }

    // Get position
    if (Platform.isAndroid) {
      return Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      );
    } else if (Platform.isIOS) {
      return Geolocator.getCurrentPosition(
        locationSettings: AppleSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 10,
        ),
      );
    }

    // Fallback
    return Geolocator.getCurrentPosition();
  }

  Future<String> getCurrentAddress() async {
    try {
      // Check permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        return 'Location permission denied';
      }
      if (permission == LocationPermission.denied) {
        return 'Location permission denied';
      }

      // Get position with proper await
      Position position;
      if (Platform.isAndroid) {
        position = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            timeLimit: const Duration(seconds: 10),
          ),
        );
      } else if (Platform.isIOS) {
        position = await Geolocator.getCurrentPosition(
          locationSettings: AppleSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 10,
            timeLimit: const Duration(seconds: 10),
          ),
        );
      } else {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      }

      // Reverse geocode
      final placemarks = await Geocoding().placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final parts = <String>[];
        if (place.locality != null && place.locality!.isNotEmpty) {
          parts.add(place.locality!);
        }
        if (place.country != null && place.country!.isNotEmpty) {
          parts.add(place.country!);
        }
        return parts.isNotEmpty ? parts.join(', ') : 'Unknown location';
      }

      return 'Unknown location';
    } catch (e) {
      return 'Unable to get location';
    }
  }
}
