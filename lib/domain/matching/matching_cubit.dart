import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/interface/matching/i_matching_service.dart';
import 'package:vanguard_mobile/domain/matching/matching_state.dart';

class MatchingCubit extends Cubit<MatchingState> {
  MatchingCubit(this._service) : super(MatchingState()) {
    _streamSubscription = _service.matchStream.listen(_onRoomUpdate);
  }

  final IMatchingService _service;
  StreamSubscription<VoiceRoom?>? _streamSubscription;
  Timer? _aiFallbackTimer;

  // ---------------------------------------------------------------------------
  // Public methods
  // ---------------------------------------------------------------------------

  Future<void> startMatching(String role) async {
    emit(state.copyWith(isSearching: true, role: role, error: null));
    _startAIFallbackTimer(role);

    try {
      await _service.joinQueue(role);
    } catch (e) {
      _cancelAIFallbackTimer();
      emit(state.copyWith(isSearching: false, error: e.toString()));
    }
  }

  /// Connects the user straight to the AI voice assistant, skipping the human
  /// matching queue. Emits an AI [VoiceRoom] so listeners navigate to the AI
  /// session page.
  Future<void> startAiAssistant() async {
    _cancelAIFallbackTimer();
    emit(state.copyWith(isSearching: false, role: 'requester', error: null));
    try {
      final userId =
          Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';
      final aiRoom = await _service.createAIRoom(userId);
      emit(state.copyWith(isSearching: false, currentRoom: aiRoom));
    } catch (e) {
      emit(state.copyWith(isSearching: false, error: e.toString()));
    }
  }

  Future<void> cancelMatching() async {
    _cancelAIFallbackTimer();
    await _service.leaveQueue();
    emit(state.copyWith(isSearching: false, currentRoom: null));
  }

  Future<void> endCall() async {
    final room = state.currentRoom;
    if (room != null) {
      await _service.endRoom(room.roomId);
    }
    emit(MatchingState());
  }

  // ---------------------------------------------------------------------------
  // Stream handler
  // ---------------------------------------------------------------------------

  void _onRoomUpdate(VoiceRoom? room) {
    if (room == null) return;

    _cancelAIFallbackTimer();

    if (room.status == 'completed') {
      // Call completed — preserve room for navigation side-effect then reset
      _service.stopListeningRoomStatus();
      emit(
        state.copyWith(
          isSearching: false,
          currentRoom: room.copyWith(status: 'completed'),
        ),
      );
      return;
    }

    // Active / matched room
    emit(state.copyWith(isSearching: false, currentRoom: room));

    _service.listenRoomStatus(room.roomId);
  }

  // ---------------------------------------------------------------------------
  // AI fallback timer (10 s, requester only)
  // In mock mode the mock service resolves in 3 s, so this timer never fires.
  // ---------------------------------------------------------------------------

  void _startAIFallbackTimer(String role) {
    _cancelAIFallbackTimer();

    // Only arm for requester role — helpers never need AI fallback
    if (role != 'requester') return;

    _aiFallbackTimer = Timer(const Duration(seconds: 10), () async {
      if (state.isSearching &&
          state.role == 'requester' &&
          state.currentRoom == null) {
        await _redirectToAIAssistant();
      }
    });
  }

  void _cancelAIFallbackTimer() {
    _aiFallbackTimer?.cancel();
    _aiFallbackTimer = null;
  }

  Future<void> _redirectToAIAssistant() async {
    _cancelAIFallbackTimer();
    await _service.leaveQueue();

    // Works in both api mode (real user id) and mock mode ('mock-user')
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';

    final aiRoom = await _service.createAIRoom(userId);

    emit(state.copyWith(isSearching: false, currentRoom: aiRoom));
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  Future<void> close() async {
    _cancelAIFallbackTimer();
    await _streamSubscription?.cancel();
    _service.dispose();
    return super.close();
  }
}
