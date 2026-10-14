import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:rxdart/rxdart.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/interface/matching/i_matching_service.dart';

class MatchingService implements IMatchingService {
  static final _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final SupabaseClient _supabase = Supabase.instance.client;
  final _matchController = BehaviorSubject<VoiceRoom?>();

  @override
  Stream<VoiceRoom?> get matchStream => _matchController.stream;

  RealtimeChannel? _matchChannel;
  RealtimeChannel? _roomStatusChannel;

  /// While searching: keeps `last_active` fresh (the matcher only pairs people
  /// seen in the last 60 s) and polls for a room in case the Realtime INSERT
  /// event is missed, which otherwise leaves the two people in different rooms.
  Timer? _heartbeatTimer;
  Timer? _pollTimer;
  DateTime? _searchStartedAt;
  final Set<String> _deliveredRoomIds = {};

  // ---------------------------------------------------------------------------
  // Token helpers
  // ---------------------------------------------------------------------------

  /// Fetches an Agora RTC token for [channelName]/[uid] via the
  /// gen-agora-tokens edge function. Returns null for certificate-less Agora
  /// projects (which don't need a token). Retries, because with a certificate
  /// a missing token means the call cannot connect at all.
  Future<String?> getAgoraToken(String channelName, int uid) async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final response = await _supabase.functions.invoke(
          'gen-agora-tokens',
          body: {'channelName': channelName, 'uid': uid},
        );
        final data = response.data;
        if (data is Map && data['token'] != null) {
          return data['token'].toString();
        }
        return null; // token-less project (no certificate)
      } catch (e) {
        debugPrint('[MatchingService] getAgoraToken attempt $attempt error: $e');
        if (attempt < 3) {
          await Future.delayed(Duration(milliseconds: 600 * attempt));
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Queue
  // ---------------------------------------------------------------------------

  @override
  Future<void> joinQueue(String role) async {
    final userID = _supabase.auth.currentUser!.id;

    // Mark the user as available with their chosen role.
    await _supabase.from('user_availability').upsert({
      'user_id': userID,
      'role': role,
      'is_available': true,
      'last_active': DateTime.now().toUtc().toIso8601String(),
    });

    // Subscribe to realtime BEFORE calling the edge function so we never miss
    // an INSERT that races with the HTTP response.
    _listenForMatch(userID);
    _startSearchTimers(userID);

    // Ask the matcher for an immediate pairing. A "not matched" result or an
    // error is not fatal — we stay queued and the realtime listener + AI timer
    // will resolve it.
    try {
      final response = await _supabase.functions.invoke(
        'match-users',
        body: {'user_id': userID, 'role': role},
      );
      final data = response.data;
      if (data is Map && data['matched'] == true && data['room'] != null) {
        // FIX (task 3): the edge function now returns both tokens and a
        // callerRole field. Use the pre-fetched token for our side directly
        // instead of making a redundant gen-agora-tokens call.
        final callerRole = data['callerRole'] as String? ?? role;
        final embeddedToken = callerRole == 'requester'
            ? data['requesterToken'] as String?
            : data['helperToken'] as String?;

        await _handleMatchedRoom(
          Map<String, dynamic>.from(data['room'] as Map),
          embeddedToken: embeddedToken,
        );
      }
    } catch (e) {
      debugPrint(
        '[MatchingService] joinQueue match-users error (non-fatal): $e',
      );
      // No immediate match / function unavailable — remain in the queue.
    }
  }

  // ---------------------------------------------------------------------------
  // Room helpers
  // ---------------------------------------------------------------------------

  /// Constructs a [VoiceRoom] from a raw Supabase map, resolves the Agora token
  /// for the current user, and pushes the result to the match stream.
  ///
  /// [embeddedToken] — when the edge function already sent us a token in the
  /// HTTP response body, pass it here to skip the extra gen-agora-tokens call.
  /// For realtime-delivered rooms (helper side) [embeddedToken] is null and we
  /// fetch the token normally.
  Future<void> _handleMatchedRoom(
    Map<String, dynamic> roomData, {
    String? embeddedToken,
  }) async {
    final room = VoiceRoom.fromSupabase(roomData);
    // Only live human rooms are matches (AI rooms are opened directly).
    if (room.isAI || room.status != 'active') return;
    // The same room can arrive from the HTTP response, Realtime and the poll.
    if (!_deliveredRoomIds.add(room.roomId)) return;
    _stopSearchTimers();
    final currentUserId = _supabase.auth.currentUser!.id;
    final uid = room.getCurrentUserUid(currentUserId);

    if (embeddedToken != null) {
      // Token was pre-fetched by the edge function — no extra round-trip needed.
      room.agoraToken = embeddedToken;
      debugPrint(
        '[MatchingService] Using embedded token for uid=$uid channel=${room.roomId}',
      );
    } else {
      // Realtime delivery path: fetch the token ourselves.
      try {
        room.agoraToken = await getAgoraToken(room.roomId, uid);
      } catch (_) {
        // Token fetch failed — surface the room anyway for a token-less join.
        room.agoraToken = null;
      }
    }

    debugPrint(
      '[MatchingService] Room ready — '
      'roomId=${room.roomId} '
      'uid=$uid '
      'token=${room.agoraToken != null ? "set" : "null"}',
    );
    _matchController.add(room);
  }

  // ---------------------------------------------------------------------------
  // AI room (task 6: fix UID collision)
  // ---------------------------------------------------------------------------

  @override
  Future<VoiceRoom> createAIRoom(String requesterId) async {
    final roomId = 'ai-${DateTime.now().millisecondsSinceEpoch}';

    // FIX (task 6): generate a proper random Agora UID (1–2^31-1) instead of
    // hard-coding 1 for every AI room.  Both requester and AI are assigned
    // distinct UIDs so they don't collide inside the same Agora channel.
    final requesterAgoraUid =
        (DateTime.now().millisecondsSinceEpoch % 2147483646) + 1;
    // AI "helper" gets a deterministic but distinct UID derived by inverting.
    final helperAgoraUid = 2147483647 - requesterAgoraUid;

    // voice_rooms.helper_id is a UUID FK to users; AI rooms may leave it NULL.
    // Only send the configured AI user id when it is actually a UUID, otherwise
    // the insert is rejected and the call never gets a real room.
    final aiUid = dotenv.env['FLUTTER_AI_UID']?.trim();
    final helperId = aiUid != null && _uuidPattern.hasMatch(aiUid) ? aiUid : null;

    final response = await _supabase
        .from('voice_rooms')
        .insert({
          'room_id': roomId,
          'requester_id': requesterId,
          'helper_id': helperId,
          'status': 'active',
          'is_ai': true,
          'requester_agora_uid': requesterAgoraUid,
          'helper_agora_uid': helperAgoraUid,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        })
        .select()
        .single();

    return VoiceRoom.fromSupabase(response);
  }

  @override
  Future<Map<String, dynamic>?> fetchHandoverNotes(
    String requesterId, {
    Duration within = const Duration(minutes: 60),
  }) async {
    try {
      final since = DateTime.now().toUtc().subtract(within).toIso8601String();
      final rows = await _supabase
          .from('voice_rooms')
          .select('ai_context, ended_at')
          .eq('requester_id', requesterId)
          .eq('is_ai', true)
          .not('ai_context', 'is', null)
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isEmpty) return null;
      final ctx = rows.first['ai_context'];
      return ctx is Map ? Map<String, dynamic>.from(ctx) : null;
    } catch (e) {
      // Column not migrated yet / offline — the call works without notes.
      debugPrint('[MatchingService] fetchHandoverNotes failed: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Search heartbeat + missed-match poll
  // ---------------------------------------------------------------------------

  void _startSearchTimers(String userID) {
    _stopSearchTimers();
    _searchStartedAt = DateTime.now().toUtc();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      try {
        await _supabase
            .from('user_availability')
            .update({'last_active': DateTime.now().toUtc().toIso8601String()})
            .eq('user_id', userID)
            .eq('is_available', true);
      } catch (e) {
        debugPrint('[MatchingService] heartbeat failed: $e');
      }
    });
    _pollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => deliverPendingMatch(),
    );
  }

  void _stopSearchTimers() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Looks for a human room the matcher created for this user since the search
  /// started and delivers it like a Realtime match. Returns true when one was
  /// found. Used by the poll and right before falling back to AI, so a match
  /// that raced with the fallback is not lost.
  @override
  Future<bool> deliverPendingMatch() async {
    final userId = _supabase.auth.currentUser?.id;
    final started = _searchStartedAt;
    if (userId == null || started == null) return false;
    try {
      // Margin for a phone clock that is a little off from the server's.
      final since = started
          .subtract(const Duration(minutes: 2))
          .toIso8601String();
      final rows = await _supabase
          .from('voice_rooms')
          .select()
          .eq('status', 'active')
          .eq('is_ai', false)
          .or('requester_id.eq.$userId,helper_id.eq.$userId')
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isEmpty) return false;
      final room = Map<String, dynamic>.from(rows.first);
      if (_deliveredRoomIds.contains(room['room_id'])) return true;
      debugPrint('[MatchingService] Found match by poll: ${room['room_id']}');
      await _handleMatchedRoom(room);
      return true;
    } catch (e) {
      debugPrint('[MatchingService] match poll failed: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Realtime listeners
  // ---------------------------------------------------------------------------

  void _listenForMatch(String userID) {
    // Unsubscribe any stale channel before creating a new one (e.g. if
    // joinQueue is called twice without an intervening leaveQueue).
    _matchChannel?.unsubscribe();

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
            debugPrint(
              '[MatchingService] Realtime INSERT (requester) — fetching token',
            );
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
            debugPrint(
              '[MatchingService] Realtime INSERT (helper) — fetching token',
            );
            await _handleMatchedRoom(payload.newRecord);
          },
        )
        .subscribe();
  }

  // ---------------------------------------------------------------------------
  // Leave / cleanup
  // ---------------------------------------------------------------------------

  @override
  Future<void> leaveQueue() async {
    final userID = _supabase.auth.currentUser!.id;
    _stopSearchTimers();

    // FIX (task 7): only update user_availability (the table match-users
    // actually reads). The old code also tried to update matching_queue which
    // is unused by the matching logic and caused a silent no-op.
    await _supabase
        .from('user_availability')
        .update({'is_available': false})
        .eq('user_id', userID);

    // FIX (task 7): always unsubscribe the realtime channel on leave so we
    // don't fire _handleMatchedRoom after the user has cancelled.
    _matchChannel?.unsubscribe();
    _matchChannel = null;
  }

  @override
  Future<void> endRoom(String roomId) async {
    await _supabase
        .from('voice_rooms')
        .update({
          'status': 'completed',
          'ended_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('room_id', roomId);
  }

  @override
  void listenRoomStatus(String roomId) {
    _roomStatusChannel?.unsubscribe();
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
    _stopSearchTimers();
    _matchChannel?.unsubscribe();
    _roomStatusChannel?.unsubscribe();
    _matchController.close();
  }
}
