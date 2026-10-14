import 'package:flutter/foundation.dart';

class VoiceRoom {
  final String id;
  final String roomId;
  final String requesterId;
  final String helperId;
  final int? requesterUid;
  final int? helperUid;
  final String status;
  final DateTime createdAt;
  final DateTime? endedAt;
  String? agoraToken;
  final bool isAI;

  VoiceRoom({
    required this.id,
    required this.roomId,
    required this.requesterId,
    required this.helperId,
    this.requesterUid,
    this.helperUid,
    required this.status,
    required this.createdAt,
    this.endedAt,
    this.agoraToken,
    this.isAI = false,
  });

  factory VoiceRoom.fromSupabase(Map<String, dynamic> json) {
    // BIGINT from Supabase Postgres can arrive as int or String depending on
    // the driver version. Parse both to avoid a silent null that forces uid=1.
    int? parseUid(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is String) return int.tryParse(v);
      return null;
    }

    return VoiceRoom(
      id: json['id'] as String,
      roomId: json['room_id'] as String,
      requesterId: json['requester_id'] as String,
      // AI rooms may have no helper user (helper_id NULL).
      helperId: (json['helper_id'] as String?) ?? 'vanguard-ai',
      // refine-schema uses requester_agora_uid / helper_agora_uid
      requesterUid: parseUid(
        json['requester_agora_uid'] ?? json['requester_uid'],
      ),
      helperUid: parseUid(json['helper_agora_uid'] ?? json['helper_uid']),
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      endedAt: json['ended_at'] != null
          ? DateTime.parse(json['ended_at'] as String)
          : null,
      agoraToken: json['agora_token'] as String?,
      isAI: (json['is_ai'] as bool?) ?? false,
    );
  }

  /// Returns this user's Agora UID for the channel.
  /// Throws if the UID was not stored — uid=0 lets Agora auto-assign a random
  /// uid which means the other side never knows which uid to subscribe to.
  int getCurrentUserUid(String currentUserId) {
    if (currentUserId == requesterId) {
      if (requesterUid == null) {
        debugPrint(
          '[VoiceRoom] ⚠ requesterUid is null for room $roomId — '
          'falling back to 0 (Agora auto-assign). '
          'The remote side may not receive audio.',
        );
        return 0; // 0 = Agora assigns a random uid (better than 1 collision)
      }
      return requesterUid!;
    } else {
      if (helperUid == null) {
        debugPrint(
          '[VoiceRoom] ⚠ helperUid is null for room $roomId — '
          'falling back to 0 (Agora auto-assign). '
          'The remote side may not receive audio.',
        );
        return 0;
      }
      return helperUid!;
    }
  }

  VoiceRoom copyWith({
    String? id,
    String? roomId,
    String? requesterId,
    String? helperId,
    int? requesterUid,
    int? helperUid,
    String? status,
    DateTime? createdAt,
    DateTime? endedAt,
    String? agoraToken,
    bool? isAI,
  }) {
    return VoiceRoom(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      requesterId: requesterId ?? this.requesterId,
      helperId: helperId ?? this.helperId,
      requesterUid: requesterUid ?? this.requesterUid,
      helperUid: helperUid ?? this.helperUid,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      endedAt: endedAt ?? this.endedAt,
      agoraToken: agoraToken ?? this.agoraToken,
      isAI: isAI ?? this.isAI,
    );
  }
}
