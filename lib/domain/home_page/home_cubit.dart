import 'package:flutter_bloc/flutter_bloc.dart';

enum EqStatus { normal, warning }

class HomeUiState {
  const HomeUiState({
    this.panicMode = false,
    this.elderMode = false,
    this.eqStatus = EqStatus.normal,
  });

  final bool panicMode;
  final bool elderMode;
  final EqStatus eqStatus;

  HomeUiState copyWith({bool? panicMode, bool? elderMode, EqStatus? eqStatus}) {
    return HomeUiState(
      panicMode: panicMode ?? this.panicMode,
      elderMode: elderMode ?? this.elderMode,
      eqStatus: eqStatus ?? this.eqStatus,
    );
  }
}

class HomeCubit extends Cubit<HomeUiState> {
  HomeCubit() : super(const HomeUiState());

  void setPanicMode(bool value) => emit(state.copyWith(panicMode: value));
  void setElderMode(bool value) => emit(state.copyWith(elderMode: value));
  void setEqStatus(EqStatus value) => emit(state.copyWith(eqStatus: value));
}
