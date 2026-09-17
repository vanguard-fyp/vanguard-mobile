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

  const AIAssistantState({
    this.status = AIAssistantStatus.idle,
    this.messages = const [],
    this.error,
  });

  AIAssistantState copyWith({
    AIAssistantStatus? status,
    List<AIChatMessage>? messages,
    String? error,
  }) {
    return AIAssistantState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      error: error,
    );
  }
}
