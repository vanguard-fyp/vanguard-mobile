import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/home/weather.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_header_scene.dart';

WeatherInfo _weather(int code, {bool isDay = true, int? soon}) => WeatherInfo(
  city: 'Kuantan',
  temperature: 28,
  condition: 'Test',
  iconUrl: '',
  code: code,
  isDay: isDay,
  soonCode: soon,
);

void main() {
  test('weather codes map onto the sky moods', () {
    expect(skyMoodFor(0), SkyMood.clear);
    expect(skyMoodFor(3), SkyMood.cloudy);
    expect(skyMoodFor(45), SkyMood.fog);
    expect(skyMoodFor(63), SkyMood.rain);
    expect(skyMoodFor(81), SkyMood.rain);
    expect(skyMoodFor(95), SkyMood.storm);
    expect(skyMoodFor(99), SkyMood.storm);
  });

  test('rain soon is only flagged while it is still dry', () {
    expect(_weather(1, soon: 95).rainSoon, isTrue);
    expect(_weather(63, soon: 95).rainSoon, isFalse);
    expect(_weather(1, soon: 2).rainSoon, isFalse);
    expect(_weather(1).rainSoon, isFalse);
  });

  testWidgets('every sky paints without error, day and night', (tester) async {
    for (final w in <WeatherInfo?>[
      null,
      _weather(0),
      _weather(0, isDay: false),
      _weather(2, soon: 80),
      _weather(45),
      _weather(65),
      _weather(99, isDay: false),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HomeHeaderScene(height: 200, weather: w)),
        ),
      );
      await tester.pump(const Duration(seconds: 7));
      expect(tester.takeException(), isNull);
    }
  });
}
