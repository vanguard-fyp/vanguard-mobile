class VoiceCallState {
  final bool isInCall;
  final bool isSpeaking;
  final bool remoteUserPresent; // true once the remote user has joined
  final int elapsedSeconds;
  final String? error;

  /// The call is over: the other person ended it (or left on purpose).
  final bool callEnded;

  const VoiceCallState({
    this.isInCall = false,
    this.isSpeaking = false,
    this.remoteUserPresent = false,
    this.elapsedSeconds = 0,
    this.error,
    this.callEnded = false,
  });

  String get formattedTime {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  VoiceCallState copyWith({
    bool? isInCall,
    bool? isSpeaking,
    bool? remoteUserPresent,
    int? elapsedSeconds,
    String? error,
    bool? callEnded,
  }) {
    return VoiceCallState(
      isInCall: isInCall ?? this.isInCall,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      remoteUserPresent: remoteUserPresent ?? this.remoteUserPresent,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      error: error ?? this.error, // kept until the call is left (leaveCall resets the state)
      callEnded: callEnded ?? this.callEnded,
    );
  }
}
