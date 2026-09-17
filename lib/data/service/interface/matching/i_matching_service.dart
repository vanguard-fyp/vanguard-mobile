import 'package:vanguard_mobile/data/model/matching/voice_room.dart';

abstract interface class IMatchingService {
  Stream<VoiceRoom?> get matchStream;

  Future<void> joinQueue(String role);

  Future<void> leaveQueue();

  Future<void> endRoom(String roomId);

  Future<VoiceRoom> createAIRoom(String requesterId);

  void listenRoomStatus(String roomId);

  void stopListeningRoomStatus();

  void dispose();
}
