import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import 'package:vanguard_mobile/data/model/incidents/hazard_prediction.dart';
import 'package:vanguard_mobile/data/service/incidents/prediction_service.dart';

class PredictionsState {
  const PredictionsState({
    this.predictions = const [],
    this.isLoading = false,
    this.error,
  });

  /// Nearest first when the user's position is known.
  final List<HazardPrediction> predictions;
  final bool isLoading;
  final String? error;
}

/// AI early warnings shown above reported incidents on the Incidents page.
class PredictionsCubit extends Cubit<PredictionsState> {
  PredictionsCubit(this._service) : super(const PredictionsState());

  final PredictionService _service;

  Future<void> load({double? lat, double? lng}) async {
    emit(PredictionsState(predictions: state.predictions, isLoading: true));
    try {
      var list = await _service.fetchPublic();
      if (lat != null && lng != null) {
        list =
            [
              for (final p in list)
                p.withDistance(
                  p.lat != null && p.lng != null
                      ? Geolocator.distanceBetween(lat, lng, p.lat!, p.lng!) /
                            1000
                      : null,
                ),
            ]..sort(
              (a, b) => (a.distanceKm ?? double.infinity).compareTo(
                b.distanceKm ?? double.infinity,
              ),
            );
      }
      if (!isClosed) emit(PredictionsState(predictions: list));
    } catch (e) {
      // Keep what was shown; the strip simply stays as it was (or hidden).
      if (!isClosed) {
        emit(PredictionsState(predictions: state.predictions, error: '$e'));
      }
    }
  }
}
