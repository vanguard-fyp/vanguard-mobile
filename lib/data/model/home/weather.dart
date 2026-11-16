/// What the sky is doing, as far as the home illustration cares.
enum SkyMood { clear, cloudy, fog, rain, storm }

/// Maps an Open-Meteo (WMO) weather code onto a [SkyMood].
SkyMood skyMoodFor(int code) {
  if (code >= 95) return SkyMood.storm;
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
    return SkyMood.rain;
  }
  if (code == 45 || code == 48) return SkyMood.fog;
  if (code == 2 || code == 3 || (code >= 71 && code <= 86)) {
    return SkyMood.cloudy;
  }
  return SkyMood.clear;
}

class WeatherInfo {
  final String city;
  final double temperature;
  final String condition;
  final String iconUrl;

  /// Open-Meteo weather code right now.
  final int code;

  /// False after sunset at this place.
  final bool isDay;

  /// The worst weather code forecast for the next few hours, when known.
  final int? soonCode;

  WeatherInfo({
    required this.city,
    required this.temperature,
    required this.condition,
    required this.iconUrl,
    this.code = 0,
    this.isDay = true,
    this.soonCode,
  });

  SkyMood get mood => skyMoodFor(code);

  /// Dry now, but rain or a thunderstorm is forecast within the next hours.
  bool get rainSoon {
    final soon = soonCode;
    if (soon == null) return false;
    final later = skyMoodFor(soon);
    final wetNow = mood == SkyMood.rain || mood == SkyMood.storm;
    return !wetNow && (later == SkyMood.rain || later == SkyMood.storm);
  }
}
