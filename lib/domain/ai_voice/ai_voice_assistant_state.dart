import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';

enum AIAssistantStatus {
  idle,
  listening,
  thinking,
  speaking,
  paused,
  error,
}

class AIAssistantState {
  final AIAssistantStatus status;
  final List<AIChatMessage> messages;
  final String? error;

  /// The caller asked the AI for a person; the call screen starts the human
  /// handover once the reply has been spoken.
  final bool handoverRequested;

  const AIAssistantState({
    this.status = AIAssistantStatus.idle,
    this.messages = const [],
    this.error,
    this.handoverRequested = false,
  });

  AIAssistantState copyWith({
    AIAssistantStatus? status,
    List<AIChatMessage>? messages,
    String? error,
    bool? handoverRequested,
  }) {
    return AIAssistantState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      error: error,
      handoverRequested: handoverRequested ?? this.handoverRequested,
    );
  }
}
