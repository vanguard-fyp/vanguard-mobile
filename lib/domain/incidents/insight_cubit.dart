import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/data/service/interface/incidents/i_insight_service.dart';

class InsightState {
  const InsightState({
    this.localInsight,
    this.globalInsight,
    this.isLoadingLocal = false,
    this.isLoadingGlobal = false,
    this.localError,
    this.globalError,
  });

  final IncidentInsight? localInsight;
  final IncidentInsight? globalInsight;
  final bool isLoadingLocal;
  final bool isLoadingGlobal;
  final String? localError;
  final String? globalError;

  InsightState copyWith({
    IncidentInsight? localInsight,
    IncidentInsight? globalInsight,
    bool? isLoadingLocal,
    bool? isLoadingGlobal,
    String? localError,
    String? globalError,
  }) {
    return InsightState(
      localInsight: localInsight ?? this.localInsight,
      globalInsight: globalInsight ?? this.globalInsight,
      isLoadingLocal: isLoadingLocal ?? this.isLoadingLocal,
      isLoadingGlobal: isLoadingGlobal ?? this.isLoadingGlobal,
      localError: localError,
      globalError: globalError,
    );
  }
}

/// Loads AI situational insights for the Local and Global incident scopes.
///
/// Backed by [IInsightService] (`GET /incidents/insights`): facts are computed
/// by the backend and phrased by the LLM, with rule-based wording as fallback.
class InsightCubit extends Cubit<InsightState> {
  InsightCubit(this._service) : super(const InsightState());

  final IInsightService _service;

  Future<void> loadLocal({double? lat, double? lng, String? query}) async {
    emit(state.copyWith(isLoadingLocal: true, localError: null));
    try {
      final insight = await _service.fetchInsight(
        scope: 'local',
        lat: lat,
        lng: lng,
        query: query,
      );
      emit(state.copyWith(localInsight: insight, isLoadingLocal: false));
    } catch (e) {
      emit(state.copyWith(isLoadingLocal: false, localError: e.toString()));
    }
  }

  Future<void> loadGlobal({String? query}) async {
    emit(state.copyWith(isLoadingGlobal: true, globalError: null));
    try {
      final insight = await _service.fetchInsight(
        scope: 'global',
        query: query,
      );
      emit(state.copyWith(globalInsight: insight, isLoadingGlobal: false));
    } catch (e) {
      emit(state.copyWith(isLoadingGlobal: false, globalError: e.toString()));
    }
  }
}
