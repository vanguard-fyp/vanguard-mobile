import 'package:vanguard_mobile/data/model/matching/voice_room.dart';

class MatchingState {
  final bool isSearching;
  final String? role;
  final VoiceRoom? currentRoom;
  final String? error;

  MatchingState({
    this.isSearching = false,
    this.role,
    this.currentRoom,
    this.error,
  });

  MatchingState copyWith({
    bool? isSearching,
    String? role,
    VoiceRoom? currentRoom,
    String? error,
  }) {
    return MatchingState(
      isSearching: isSearching ?? this.isSearching,
      role: role ?? this.role,
      currentRoom: currentRoom ?? this.currentRoom,
      error: error ?? this.error,
    );
  }
}
