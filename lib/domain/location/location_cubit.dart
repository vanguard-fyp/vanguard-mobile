import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';

class LocationCubit extends Cubit<AsyncState<String>> {
  LocationCubit(this._service) : super(const AsyncState());
  final LocationService _service;

  Future<void> load() async {
    emit(const AsyncState(isLoading: true));
    try {
      emit(AsyncState(data: await _service.getCurrentAddress()));
    } catch (error) {
      emit(AsyncState(error: error.toString()));
    }
  }
}

class AsyncState<T> {
  const AsyncState({this.data, this.isLoading = false, this.error});
  final T? data;
  final bool isLoading;
  final String? error;
}
