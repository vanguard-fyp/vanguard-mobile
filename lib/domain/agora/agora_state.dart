class VoiceCallState {
  final bool isInCall;
  final bool isSpeaking;
  final int elapsedSeconds;
  final String? error;

  const VoiceCallState({
    this.isInCall = false,
    this.isSpeaking = false,
    this.elapsedSeconds = 0,
    this.error,
  });

  String get formattedTime {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  VoiceCallState copyWith({
    bool? isInCall,
    bool? isSpeaking,
    int? elapsedSeconds,
    String? error,
  }) {
    return VoiceCallState(
      isInCall: isInCall ?? this.isInCall,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      error: error,
    );
  }
}
