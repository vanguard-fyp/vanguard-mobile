import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:rxdart/rxdart.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/interface/matching/i_matching_service.dart';

class MatchingService implements IMatchingService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final _matchController = BehaviorSubject<VoiceRoom?>();

  @override
  Stream<VoiceRoom?> get matchStream => _matchController.stream;

  RealtimeChannel? _matchChannel;
  RealtimeChannel? _roomStatusChannel;

  /// Fetches an Agora RTC token for [channelName]/[uid]. Returns null for
  /// certificate-less Agora projects (which don't require a token).
  Future<String?> getAgoraToken(String channelName, int uid) async {
    final response = await _supabase.functions.invoke(
      'gen-agora-tokens',
      body: {'channelName': channelName, 'uid': uid},
    );
    final data = response.data;
    if (data is Map && data['token'] != null) {
      return data['token'].toString();
    }
    return null; // token-less join (testing mode)
  }

  @override
  Future<void> joinQueue(String role) async {
    final userID = _supabase.auth.currentUser!.id;

    // Update availability
    await _supabase.from('user_availability').upsert({
      'user_id': userID,
      'role': role,
      'is_available': true,
      'last_active': DateTime.now().toIso8601String(),
    });

    // Listen for matches (realtime) — this is how a match arrives when a
    // counterpart shows up after we've already joined the queue.
    _listenForMatch(userID);

    // Ask the matcher for an immediate pairing. A missing/failed function or a
    // "not matched" result is NOT an error: we simply stay queued and let the
    // realtime listener / AI-fallback timer resolve it.
    try {
      final response = await _supabase.functions.invoke(
        'match-users',
        body: {'user_id': userID, 'role': role},
      );
      final data = response.data;
      if (data is Map && data['matched'] == true && data['room'] != null) {
        await _handleMatchedRoom(
          Map<String, dynamic>.from(data['room'] as Map),
        );
      }
    } catch (_) {
      // No immediate match / function unavailable — remain in the queue.
    }
  }

  // Extract the token fetching logic
  Future<void> _handleMatchedRoom(Map<String, dynamic> roomData) async {
    final room = VoiceRoom.fromSupabase(roomData);
    final currentUserId = _supabase.auth.currentUser!.id;

    // Get UID for current user
    final uid = room.getCurrentUserUid(currentUserId);

    try {
      // Fetch token for Agora (may be null for certificate-less projects).
      room.agoraToken = await getAgoraToken(room.roomId, uid);
    } catch (_) {
      // Token fetch failed — still surface the room so the call can attempt a
      // token-less join rather than dropping the user.
      room.agoraToken = null;
    }
    _matchController.add(room);
  }

  @override
  Future<VoiceRoom> createAIRoom(String requesterId) async {
    final roomId = 'ai-${DateTime.now().millisecondsSinceEpoch}';

    final response = await _supabase
        .from('voice_rooms')
        .insert({
          'room_id': roomId,
          'requester_id': requesterId,
          'helper_id': dotenv.env['FLUTTER_AI_UID'],
          'status': 'active',
          'is_ai': true,
          // refine-schema columns: requester_agora_uid / helper_agora_uid
          'requester_agora_uid': 1,
          'created_at': DateTime.now().toIso8601String(),
        })
        .select()
        .single();

    final roomData = response;

    return VoiceRoom.fromSupabase(roomData);
  }

  void _listenForMatch(String userID) {
    _matchChannel = _supabase
        .channel('match_channel_$userID')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'voice_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'requester_id',
            value: userID,
          ),
          callback: (payload) async {
            await _handleMatchedRoom(payload.newRecord);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'voice_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'helper_id',
            value: userID,
          ),
          callback: (payload) async {
            await _handleMatchedRoom(payload.newRecord);
          },
        )
        .subscribe();
  }

  @override
  Future<void> leaveQueue() async {
    final userID = _supabase.auth.currentUser!.id;

    await _supabase
        .from('matching_queue')
        .update({'status': 'cancelled'})
        .eq('user_id', userID)
        .eq('status', 'waiting');

    await _supabase
        .from('user_availability')
        .update({'is_available': false})
        .eq('user_id', userID);

    _matchChannel?.unsubscribe();
  }

  @override
  Future<void> endRoom(String roomId) async {
    await _supabase
        .from('voice_rooms')
        .update({
          'status': 'completed',
          'ended_at': DateTime.now().toIso8601String(),
        })
        .eq('room_id', roomId);
  }

  @override
  void listenRoomStatus(String roomId) {
    _roomStatusChannel = _supabase
        .channel('voice_room_status_$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'voice_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: roomId,
          ),
          callback: (payload) {
            final status = payload.newRecord['status'];

            if (status == 'completed') {
              // emit completed room
              final room = VoiceRoom.fromSupabase(payload.newRecord);
              _matchController.add(room);
            }
          },
        )
        .subscribe();
  }

  @override
  void stopListeningRoomStatus() {
    _roomStatusChannel?.unsubscribe();
    _roomStatusChannel = null;
  }

  @override
  void dispose() {
    _matchChannel?.unsubscribe();
    _matchController.close();
  }
}
