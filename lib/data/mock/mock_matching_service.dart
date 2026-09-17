import 'package:rxdart/rxdart.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/interface/matching/i_matching_service.dart';

/// In-memory mock for [IMatchingService].
///
/// Simulates a 3-second queue search, then emits a fixed [VoiceRoom] so the
/// matching flow can be exercised without any Supabase connectivity.
class MockMatchingService implements IMatchingService {
  final _controller = BehaviorSubject<VoiceRoom?>();

  @override
  Stream<VoiceRoom?> get matchStream => _controller.stream;

  /// Simulates joining the queue.  After a 3-second delay a mock peer-to-peer
  /// [VoiceRoom] is pushed onto the stream.
  @override
  Future<void> joinQueue(String role) async {
    await Future.delayed(const Duration(seconds: 3));
    _controller.add(
      VoiceRoom(
        id: 'mock-room-1',
        roomId: 'mock-channel',
        requesterId: 'mock-user',
        helperId: 'mock-helper',
        requesterUid: 1,
        helperUid: 2,
        status: 'active',
        createdAt: DateTime.now(),
        agoraToken: 'mock-token',
        isAI: false,
      ),
    );
  }

  @override
  Future<void> leaveQueue() async {}

  @override
  Future<void> endRoom(String roomId) async {}

  /// Returns a stub AI [VoiceRoom].  Used by the AI-fallback path in
  /// [MatchingCubit] when no human helper is found within the timeout window.
  @override
  Future<VoiceRoom> createAIRoom(String requesterId) async {
    return VoiceRoom(
      id: 'mock-ai-room-1',
      roomId: 'mock-ai-channel',
      requesterId: requesterId,
      helperId: 'ai-assistant',
      requesterUid: 1,
      helperUid: 0,
      status: 'active',
      createdAt: DateTime.now(),
      agoraToken: 'mock-token',
      isAI: true,
    );
  }

  @override
  void listenRoomStatus(String roomId) {}

  @override
  void stopListeningRoomStatus() {}

  @override
  void dispose() => _controller.close();
}
