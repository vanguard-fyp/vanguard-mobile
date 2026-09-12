class AIChatMessage {
  final String role; // 'user' | 'assistant'
  final String content;

  AIChatMessage({
    required this.role,
    required this.content,
  });

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
      };
}
