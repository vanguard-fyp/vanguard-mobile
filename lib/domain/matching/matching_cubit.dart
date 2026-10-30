import 'dart:async';

import 'package:flutter/foundation.dart';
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

  /// Joins the matching queue. [aiFallback] arms the 10 s Vanguard AI
  /// fallback for requesters; it is off when re-queuing after an AI handover.
  Future<void> startMatching(String role, {bool aiFallback = true}) async {
    emit(
      state.copyWith(
        isSearching: true,
        role: role,
        error: null,
        clearRoom: true,
        aiFallback: aiFallback,
      ),
    );
    if (aiFallback) _startAIFallbackTimer(role);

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
    final aiRoom = await openAIRoom();
    emit(state.copyWith(isSearching: false, currentRoom: aiRoom));
  }

  /// Creates a persisted AI [VoiceRoom] for the signed-in user. Never throws:
  /// if the insert fails the caller still gets a local-only AI room so they are
  /// always connected to Vanguard AI Assist (the failure is logged).
  Future<VoiceRoom> openAIRoom() async {
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';
    try {
      return await _service.createAIRoom(userId);
    } catch (e) {
      debugPrint(
        '[MatchingCubit] createAIRoom failed, using local AI room: $e',
      );
      final ts = DateTime.now().millisecondsSinceEpoch;
      return VoiceRoom(
        id: 'ai-$ts',
        roomId: 'ai-assist-$ts',
        requesterId: userId,
        helperId: 'vanguard-ai',
        status: 'active',
        createdAt: DateTime.now(),
        isAI: true,
      );
    }
  }

  Future<void> cancelMatching() async {
    _cancelAIFallbackTimer();
    await _service.leaveQueue();
    // FIX (task 4): use clearRoom:true so currentRoom is actually set to null.
    emit(state.copyWith(isSearching: false, clearRoom: true));
  }

  /// AI handover notes for the caller in a human call (helper side).
  Future<Map<String, dynamic>?> fetchHandoverNotes(String requesterId) =>
      _service.fetchHandoverNotes(requesterId);

  /// Marks an AI room completed when its session ends (AI rooms are created
  /// directly, so nothing else closes them). Best effort.
  Future<void> closeAIRoom(String roomId) async {
    try {
      await _service.endRoom(roomId);
    } catch (_) {}
    if (state.currentRoom?.roomId == roomId) {
      emit(state.copyWith(clearRoom: true));
    }
  }

  /// Marks the room completed so the other side's call ends too.
  Future<void> endCall([String? roomId]) async {
    final id = roomId ?? state.currentRoom?.roomId;
    _service.stopListeningRoomStatus();
    if (id != null) {
      await _service.endRoom(id);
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
    try {
      await _service.leaveQueue();
    } catch (_) {}

    // A helper may have been matched with us just before we left the queue
    // (and the Realtime event missed). Join that person instead of leaving
    // them waiting alone in the room.
    if (await _service.deliverPendingMatch()) return;
    if (state.currentRoom != null) return;

    final aiRoom = await openAIRoom();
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
