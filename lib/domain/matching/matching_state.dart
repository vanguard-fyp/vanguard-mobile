import 'package:vanguard_mobile/data/model/matching/voice_room.dart';

class MatchingState {
  final bool isSearching;
  final String? role;
  final VoiceRoom? currentRoom;
  final String? error;

  /// Whether Vanguard AI answers if no human connects within 10 s. False when
  /// the caller explicitly asked the AI to hand over to a human.
  final bool aiFallback;

  MatchingState({
    this.isSearching = false,
    this.role,
    this.currentRoom,
    this.error,
    this.aiFallback = true,
  });

  // FIX (task 4): The previous copyWith always fell back to `this.currentRoom`
  // when the caller passed null, making it impossible to clear the room (e.g.
  // after a call ends). The `clearRoom` flag explicitly sets it to null.
  MatchingState copyWith({
    bool? isSearching,
    String? role,
    VoiceRoom? currentRoom,
    bool clearRoom = false,
    String? error,
    bool? aiFallback,
  }) {
    return MatchingState(
      isSearching: isSearching ?? this.isSearching,
      role: role ?? this.role,
      currentRoom: clearRoom ? null : (currentRoom ?? this.currentRoom),
      error: error,
      aiFallback: aiFallback ?? this.aiFallback,
    );
  }
}
