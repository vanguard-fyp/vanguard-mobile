import 'package:supabase_flutter/supabase_flutter.dart';
import '../model/ai_chat_message.dart';

class AIVoiceService {
  final _supabase = Supabase.instance.client;

  Future<String> askAI(List<AIChatMessage> messages) async {
    final response = await _supabase.functions.invoke(
      'ai-voice',
      body: {
        'messages': messages.map((m) => m.toJson()).toList(),
      },
    );

    if (response.data == null) {
      throw Exception('AI response failed');
    }

    return response.data['reply'];
  }
}
