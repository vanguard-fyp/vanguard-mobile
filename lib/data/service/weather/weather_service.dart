import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/data/model/home/weather.dart';

class WeatherService {
  Future<WeatherInfo?> fetchWeather(double lat, double lon, String city) async {
    try {
      final url =
          'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true';
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final current = data['current_weather'];
        if (current != null) {
          final temp = current['temperature']?.toDouble() ?? 0;
          final code = current['weathercode']?.toInt() ?? 0;
          final weatherMap = _weatherCodeMap(code);

          return WeatherInfo(
            city: city,
            temperature: temp,
            condition: weatherMap['desc']!,
            iconUrl: weatherMap['icon']!,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  Map<String, String> _weatherCodeMap(int code) {
    if (code == 0) return {'desc': 'Clear', 'icon': '☀️'};
    if (code == 1 || code == 2) return {'desc': 'Partly Cloudy', 'icon': '⛅'};
    if (code == 3) return {'desc': 'Cloudy', 'icon': '☁️'};
    if (code >= 61 && code <= 67) return {'desc': 'Rain', 'icon': '🌧️'};
    if (code >= 71 && code <= 77) return {'desc': 'Snow', 'icon': '❄️'};
    return {'desc': 'Unknown', 'icon': '🌡️'};
  }

  Future<List<Map<String, dynamic>>> getNearbyCities(
    double lat,
    double lon, {
    int limit = 3,
  }) async {
    final url =
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lon';
    final response = await http.get(
      Uri.parse(url),
      headers: {'User-Agent': 'VanguardApp/1.0'},
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final address = data['address'] ?? {};

      // Try multiple fields to get a human-readable city name
      final city =
          address['city'] ??
          address['town'] ??
          address['village'] ??
          address['municipality'] ??
          address['county'] ??
          address['state'] ??
          'Unknown';

      // Current location
      final result = [
        {'name': city, 'lat': lat, 'lon': lon},
      ];

      // Nearby coordinates offsets (approx)
      final offsets = [
        {'latOffset': 0.5, 'lonOffset': 0.5},
        {'latOffset': -0.5, 'lonOffset': 0.5},
        {'latOffset': 0.5, 'lonOffset': -0.5},
      ];

      for (final off in offsets) {
        // Reverse geocode each offset to get the real city name
        final nearbyLat = lat + off['latOffset']!;
        final nearbyLon = lon + off['lonOffset']!;
        final nearbyCityName = await getCityName(nearbyLat, nearbyLon);
        result.add({
          'name': nearbyCityName,
          'lat': nearbyLat,
          'lon': nearbyLon,
        });
      }

      return result.take(limit).toList();
    }

    return [];
  }

  /// Helper function to reverse geocode a coordinate
  Future<String> getCityName(double lat, double lon) async {
    final url =
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lon';
    final response = await http.get(
      Uri.parse(url),
      headers: {'User-Agent': 'VanguardApp/1.0'},
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final address = data['address'] ?? {};
      return address['city'] ??
          address['town'] ??
          address['village'] ??
          address['municipality'] ??
          address['county'] ??
          address['state'] ??
          'Unknown';
    }

    return 'Unknown';
  }
}
