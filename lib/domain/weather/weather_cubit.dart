import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vanguard_mobile/data/model/home/weather.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/data/service/weather/weather_service.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';

class WeatherCubit extends Cubit<AsyncState<List<WeatherInfo>>> {
  WeatherCubit(this._locationService, this._weatherService)
      : super(const AsyncState());
  final LocationService _locationService;
  final WeatherService _weatherService;

  Future<void> loadNearby() async {
    emit(const AsyncState(isLoading: true));
    try {
      Position? position;
      try {
        position = await _locationService.getCurrentLocation();
      } catch (_) {}
      final cities = position == null
          ? const [
              {'name': 'Kuala Lumpur', 'lat': 3.139, 'lon': 101.6869},
              {'name': 'Shah Alam', 'lat': 3.0738, 'lon': 101.5183},
              {'name': 'Johor Bahru', 'lat': 1.4927, 'lon': 103.7414},
            ]
          : await _weatherService.getNearbyCities(
              position.latitude,
              position.longitude,
              limit: 4,
            );
      final weather = <WeatherInfo>[];
      for (final city in cities) {
        final item = await _weatherService.fetchWeather(
          (city['lat'] as num).toDouble(),
          (city['lon'] as num).toDouble(),
          city['name'] as String,
        );
        if (item != null) weather.add(item);
      }
      emit(AsyncState(data: weather));
    } catch (error) {
      emit(AsyncState(error: error.toString()));
    }
  }
}
