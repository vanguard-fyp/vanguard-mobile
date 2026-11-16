import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:vanguard_mobile/data/model/home/weather.dart';

class WeatherService {
  Future<WeatherInfo?> fetchWeather(double lat, double lon, String city) async {
    try {
      final url =
          'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m,is_day&hourly=weather_code&forecast_hours=4&current_weather=true';
      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'VanguardApp/1.0 (mobile)'},
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final current = data['current'] is Map ? data['current'] : data['current_weather'];
        if (current != null) {
          final temp = (current['temperature_2m'] ?? current['temperature'])?.toDouble() ?? 0.0;
          final code = (current['weather_code'] ?? current['weathercode'])?.toInt() ?? 0;
          final weatherMap = _weatherCodeMap(code);

          return WeatherInfo(
            city: city,
            temperature: temp,
            condition: weatherMap['desc']!,
            iconUrl: weatherMap['icon']!,
            code: code,
            isDay: (current['is_day'] as num?)?.toInt() != 0,
            soonCode: _worstSoon(data['hourly']),
          );
        }
      }
    } catch (_) {}
    return null;
  }

  /// The most severe weather code in the next few forecast hours, if any.
  int? _worstSoon(dynamic hourly) {
    final codes = hourly is Map ? hourly['weather_code'] : null;
    if (codes is! List) return null;
    int? worst;
    for (final c in codes) {
      final v = (c as num?)?.toInt();
      if (v != null && (worst == null || v > worst)) worst = v;
    }
    return worst;
  }

  Map<String, String> _weatherCodeMap(int code) {
    if (code == 0) return {'desc': 'Clear Sky', 'icon': '☀️'};
    if (code == 1) return {'desc': 'Mainly Clear', 'icon': '🌤️'};
    if (code == 2) return {'desc': 'Partly Cloudy', 'icon': '⛅'};
    if (code == 3) return {'desc': 'Overcast', 'icon': '☁️'};
    if (code == 45 || code == 48) return {'desc': 'Fog', 'icon': '🌫️'};
    if (code >= 51 && code <= 55) return {'desc': 'Drizzle', 'icon': '🌦️'};
    if (code >= 56 && code <= 57) return {'desc': 'Freezing Drizzle', 'icon': '🌨️'};
    if (code == 61) return {'desc': 'Slight Rain', 'icon': '🌧️'};
    if (code == 63) return {'desc': 'Moderate Rain', 'icon': '🌧️'};
    if (code == 65) return {'desc': 'Heavy Rain', 'icon': '🌧️'};
    if (code == 66 || code == 67) return {'desc': 'Freezing Rain', 'icon': '🌨️'};
    if (code >= 71 && code <= 77) return {'desc': 'Snow', 'icon': '❄️'};
    if (code == 80) return {'desc': 'Slight Showers', 'icon': '🌦️'};
    if (code == 81) return {'desc': 'Rain Showers', 'icon': '🌧️'};
    if (code == 82) return {'desc': 'Heavy Showers', 'icon': '⛈️'};
    if (code == 85 || code == 86) return {'desc': 'Snow Showers', 'icon': '🌨️'};
    if (code == 95) return {'desc': 'Thunderstorm', 'icon': '⛈️'};
    if (code == 96 || code == 99) return {'desc': 'Severe Thunderstorm', 'icon': '⛈️'};
    return {'desc': 'Fair', 'icon': '🌡️'};
  }

  Future<List<Map<String, dynamic>>> getNearbyCities(
    double lat,
    double lon, {
    int limit = 4,
  }) async {
    final results = <Map<String, dynamic>>[];
    try {
      final currentCity = await getCityName(lat, lon);
      results.add({
        'name': currentCity != 'Unknown' ? currentCity : 'Current Location',
        'lat': lat,
        'lon': lon,
      });
    } catch (_) {
      results.add({
        'name': 'Current Location',
        'lat': lat,
        'lon': lon,
      });
    }

    // Default high-impact Malaysian regional monitoring hubs
    final majorHubs = const [
      {'name': 'Kuala Lumpur', 'lat': 3.1390, 'lon': 101.6869},
      {'name': 'Shah Alam', 'lat': 3.0738, 'lon': 101.5183},
      {'name': 'Petaling Jaya', 'lat': 3.1073, 'lon': 101.6067},
      {'name': 'Johor Bahru', 'lat': 1.4927, 'lon': 103.7414},
      {'name': 'George Town', 'lat': 5.4141, 'lon': 100.3288},
      {'name': 'Kuantan', 'lat': 3.8168, 'lon': 103.3317},
      {'name': 'Kota Kinabalu', 'lat': 5.9804, 'lon': 116.0735},
      {'name': 'Kuching', 'lat': 1.5533, 'lon': 110.3592},
    ];

    for (final hub in majorHubs) {
      if (results.length >= limit) break;
      // Skip if very close to current location
      final double hubLat = hub['lat'] as double;
      final double hubLon = hub['lon'] as double;
      if ((hubLat - lat).abs() < 0.05 && (hubLon - lon).abs() < 0.05) continue;
      results.add(hub);
    }

    return results.take(limit).toList();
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
