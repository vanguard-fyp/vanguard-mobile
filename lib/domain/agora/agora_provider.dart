import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/service/matching/agora_service.dart';
import 'package:vanguard_mobile/domain/agora/agora_state.dart';

class VoiceCallCubit extends Cubit<VoiceCallState> {
  VoiceCallCubit(this._service) : super(const VoiceCallState());

  final AgoraService _service;
  Timer? _timer;

  Future<void> joinCall(
    String appId,
    String token,
    String channelName,
    int uid,
  ) async {
    try {
      await _service.initialize(appId);
      await _service.joinChannel(token, channelName, uid);

      // Mic is unmuted by default after join — reflect that in state.
      // emit(state.copyWith(isInCall: true, isSpeaking: true));
      _startTimer();
    } catch (e) {
      emit(state.copyWith(error: e.toString()));
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      emit(state.copyWith(
        elapsedSeconds: state.elapsedSeconds + 1,
      ));
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> startSpeaking() async {
    await _service.startSpeaking();
    emit(state.copyWith(isSpeaking: true));
  }

  Future<void> stopSpeaking() async {
    await _service.stopSpeaking();
    emit(state.copyWith(isSpeaking: false));
  }

  Future<void> leaveCall() async {
    _stopTimer();
    await _service.leaveChannel();
    emit(const VoiceCallState());
  }

  @override
  Future<void> close() async {
    _stopTimer();
    await _service.dispose();
    return super.close();
  }
}
