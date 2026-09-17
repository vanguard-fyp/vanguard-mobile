import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';

class AIVoiceService {
  SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<String> askAI(List<AIChatMessage> messages) async {
    try {
      final client = _supabase;
      if (client != null) {
        final response = await client.functions.invoke(
          'ai-voice',
          body: {'messages': messages.map((m) => m.toJson()).toList()},
        );

        if (response.data != null && response.data['reply'] != null) {
          return response.data['reply'] as String;
        }
      }
    } catch (_) {
      // Fallback below
    }

    // Smart Local Disaster Copilot Fallback
    final lastMsg = messages.isNotEmpty
        ? messages.last.content.toLowerCase()
        : '';
    if (lastMsg.contains('flood') ||
        lastMsg.contains('air') ||
        lastMsg.contains('banjir')) {
      return "For flood situations: Move to high ground immediately. Avoid walking or driving through moving flood water. Turn off electricity at the main switch and keep emergency items packed.";
    } else if (lastMsg.contains('shelter') ||
        lastMsg.contains('relief') ||
        lastMsg.contains('pusat')) {
      return "To locate nearest relief shelters, check the Map tab in Vanguard. Ensure you have your medical ID and emergency kit ready before evacuating.";
    } else if (lastMsg.contains('contact') ||
        lastMsg.contains('call') ||
        lastMsg.contains('police') ||
        lastMsg.contains('bomba')) {
      return "Emergency Contacts: Call 999 for Police & Ambulance, 994 for Bomba Fire & Rescue, and 991 for Civil Defence (APM).";
    } else if (lastMsg.contains('first aid') ||
        lastMsg.contains('medical') ||
        lastMsg.contains('bleed') ||
        lastMsg.contains('cpr')) {
      return "For medical emergencies: Apply direct pressure with clean cloth to bleeding wounds. If unresponsive, call 999 and initiate hands-only CPR at 100-120 beats per minute.";
    } else if (lastMsg.contains('landslide') ||
        lastMsg.contains('tanah runtuh')) {
      return "For landslide hazards: Evacuate immediately if you notice slope cracking or unusual tree tilting. Stay alert during continuous downpours and avoid steep slopes.";
    } else {
      return "I'm your Vanguard Emergency Copilot. I can assist with disaster evacuation, nearest shelter navigation, first aid instructions, and connecting with emergency responders. How can I assist you right now?";
    }
  }
}
