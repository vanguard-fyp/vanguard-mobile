import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:just_audio/just_audio.dart';
import 'package:vanguard_mobile/data/service/matching/agora_service.dart';
import 'package:vanguard_mobile/domain/agora/agora_state.dart';

class VoiceCallCubit extends Cubit<VoiceCallState> {
  VoiceCallCubit(this._service) : super(const VoiceCallState());

  final AgoraService _service;
  Timer? _timer;
  Timer? _joinTimeout;
  final AudioPlayer _chime = AudioPlayer();

  /// Short tone when the other person joins or leaves. Never blocks the call.
  Future<void> _playChime(String name) async {
    try {
      await _chime.setAsset('assets/sounds/$name.wav');
      await _chime.play();
    } catch (e) {
      debugPrint('[VoiceCallCubit] chime failed: $e');
    }
  }

  Future<void> joinCall(
    String appId,
    String token,
    String channelName,
    int uid,
  ) async {
    try {
      // Wire up ALL service callbacks before init so we never miss an event.
      _service.onJoinedChannel = (localUid) {
        // This fires from onJoinChannelSuccess — the real confirmation that
        // this device is inside the Agora channel. Only set isInCall here.
        debugPrint(
          '[VoiceCallCubit] ✓ Channel joined, localUid=$localUid — '
          'setting isInCall=true',
        );
        _joinTimeout?.cancel();
        emit(state.copyWith(isInCall: true, isSpeaking: true));
        _startTimer();
      };

      _service.onFatalError = (message) {
        debugPrint('[VoiceCallCubit] fatal: $message');
        _joinTimeout?.cancel();
        if (!isClosed) emit(state.copyWith(error: message));
      };

      _service.onRemoteUserJoined = (remoteUid) {
        debugPrint(
          '[VoiceCallCubit] Remote user joined uid=$remoteUid — '
          'setting remoteUserPresent=true',
        );
        if (isClosed) return;
        emit(state.copyWith(remoteUserPresent: true));
        _playChime('call_join');
      };

      _service.onRemoteUserLeft = (remoteUid, quit) {
        debugPrint(
          '[VoiceCallCubit] Remote user left uid=$remoteUid quit=$quit',
        );
        if (isClosed) return;
        // A dropped connection may come back; leaving on purpose ends the call.
        emit(
          state.copyWith(
            remoteUserPresent: false,
            callEnded: quit ? true : null,
          ),
        );
        _playChime('call_leave');
      };

      await _service.initialize(appId);
      await _service.joinChannel(token, channelName, uid);
      _joinTimeout?.cancel();
      _joinTimeout = Timer(const Duration(seconds: 20), () {
        if (!isClosed && !state.isInCall && state.error == null) {
          emit(
            state.copyWith(
              error: "Couldn't connect the voice call. Check your internet connection and try again.",
            ),
          );
        }
      });

      // Do NOT emit isInCall here — wait for onJoinChannelSuccess callback
      // above which is the real confirmation from the Agora SDK.
      // setMaxVolume is called after join so the engine is ready.
      await _service.setMaxVolume();
    } catch (e, stack) {
      debugPrint('[VoiceCallCubit] joinCall error: $e\n$stack');
      emit(state.copyWith(error: e.toString()));
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isClosed) {
        emit(state.copyWith(elapsedSeconds: state.elapsedSeconds + 1));
      }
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

  Future<void> setSpeaker(bool enabled) async {
    await _service.setSpeaker(enabled);
  }

  Future<void> startLoopbackTest() async {
    await _service.startLoopbackTest();
  }

  Future<void> stopLoopbackTest() async {
    await _service.stopLoopbackTest();
  }

  /// The other side ended the call (seen in the room status).
  void markEnded() {
    if (!isClosed && !state.callEnded) emit(state.copyWith(callEnded: true));
  }

  Future<void> leaveCall() async {
    _stopTimer();
    _joinTimeout?.cancel();
    await _service.leaveChannel();
    emit(const VoiceCallState());
  }

  @override
  Future<void> close() async {
    _stopTimer();
    _joinTimeout?.cancel();
    _service.onJoinedChannel = null;
    _service.onFatalError = null;
    _service.onRemoteUserJoined = null;
    _service.onRemoteUserLeft = null;
    await _service.leaveChannel();
    await _service.dispose();
    await _chime.dispose();
    return super.close();
  }
}
