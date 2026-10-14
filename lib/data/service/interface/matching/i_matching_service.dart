import 'package:vanguard_mobile/data/model/matching/voice_room.dart';

abstract interface class IMatchingService {
  Stream<VoiceRoom?> get matchStream;

  Future<void> joinQueue(String role);

  Future<void> leaveQueue();

  /// Delivers (through [matchStream]) a human room the matcher already created
  /// for this user during the current search, if any. True when one exists.
  Future<bool> deliverPendingMatch();

  Future<void> endRoom(String roomId);

  Future<VoiceRoom> createAIRoom(String requesterId);

  /// AI handover notes for [requesterId]'s most recent AI call handed over in
  /// the last [within] (location, hazard, what they said, what the AI
  /// advised), or null when there is none.
  Future<Map<String, dynamic>?> fetchHandoverNotes(
    String requesterId, {
    Duration within = const Duration(minutes: 60),
  });

  void listenRoomStatus(String roomId);

  void stopListeningRoomStatus();

  void dispose();
}
