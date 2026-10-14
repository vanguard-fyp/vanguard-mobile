import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';

/// One AI emergency-call turn as returned by the backend call agent.
class AICallTurn {
  const AICallTurn({
    required this.steps,
    this.extracted = const {},
    this.fromBackend = true,
    this.replyText,
    this.places = const [],
    this.handoverSuggested = false,
  });

  /// Up to 3 short, actionable guidance steps (older backends).
  final List<String> steps;

  /// The conversational reply (spoken and shown).
  final String? replyText;

  /// Real nearby places found for the caller, best first.
  final List<AICallPlace> places;

  /// The caller asked for a person: start the human handover.
  final bool handoverSuggested;

  /// Details the agent pulled from the conversation so far
  /// (`location`, `hazard_type`; values may be null).
  final Map<String, dynamic> extracted;

  /// False when the reply came from the on-device keyword fallback.
  final bool fromBackend;

  /// The reply for the chat bubble / TTS.
  String get reply => (replyText != null && replyText!.isNotEmpty)
      ? replyText!
      : steps.length == 1
      ? steps.first
      : [for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i]}']
          .join('\n');
}

/// Client for the backend AI Emergency Call Agent
/// (`POST {API_BASE_URL}/agents/calls/{room_id}/turn|end`).
///
/// Falls back to on-device keyword guidance when the backend is unreachable so
/// the caller always gets a reply.
class AIVoiceService {
  AIVoiceService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  // A place lookup (real places + road routing) can take ~15 s on a cold cache.
  static const Duration _timeout = Duration(seconds: 40);

  String get _base => AppConfig.apiBaseUrl;

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {
      // Supabase not initialized — proceed without auth header.
    }
    return headers;
  }

  Uri _callUri(String sessionId, String action) => Uri.parse(
    '$_base/agents/calls/${Uri.encodeComponent(sessionId)}/$action',
  );

  /// Sends one caller [utterance] for [sessionId] and returns the AI guidance.
  /// [threadId] is the conversation id when it differs from the room (a caller
  /// resuming an earlier AI conversation in a new room).
  /// [lat]/[lng] is the caller's position, used to find real nearby places.
  Future<AICallTurn> sendTurn(
    String sessionId,
    String utterance, {
    String? threadId,
    double? lat,
    double? lng,
  }) async {
    try {
      final response = await _client
          .post(
            _callUri(sessionId, 'turn'),
            headers: _headers,
            body: jsonEncode({
              'utterance': utterance,
              'is_ai': true,
              'thread_id': ?threadId,
              'lat': ?lat,
              'lng': ?lng,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final steps = (decoded['steps'] as List? ?? const [])
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList();
          final replyText = decoded['reply']?.toString().trim();
          if (steps.isNotEmpty || (replyText?.isNotEmpty ?? false)) {
            final extracted = decoded['extracted'];
            return AICallTurn(
              steps: steps,
              replyText: replyText,
              extracted: extracted is Map
                  ? Map<String, dynamic>.from(extracted)
                  : const {},
              places: [
                for (final p in (decoded['places'] as List? ?? const []))
                  if (p is Map)
                    ?AICallPlace.fromJson(Map<String, dynamic>.from(p)),
              ],
              handoverSuggested: decoded['handover_suggested'] == true,
            );
          }
        }
      }
    } catch (_) {
      // Fallback below
    }

    return AICallTurn(
      steps: [
        "I can't reach the Vanguard server right now, so here is basic guidance. "
            '${_localFallback(utterance)}',
      ],
      fromBackend: false,
      handoverSuggested: _asksForHuman(utterance),
    );
  }

  /// Records a caller's request for a human responder (flips the room's
  /// `is_ai` off and logs the handover signal with the extracted context).
  /// Best effort: the caller is re-queued for a human either way.
  Future<void> requestHandover(
    String sessionId, {
    String? requesterId,
    Map<String, dynamic>? extracted,
    String? threadId,
  }) async {
    try {
      await _client
          .post(
            _callUri(sessionId, 'handover'),
            headers: _headers,
            body: jsonEncode({
              'requester_id': requesterId,
              'extracted': extracted,
              'thread_id': ?threadId,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Non-critical; matching still proceeds.
    }
  }

  /// Ends the AI session so the backend writes the call summary. Best effort.
  Future<void> endCall(
    String sessionId, {
    String? requesterId,
    String finalStatus = 'completed',
    Map<String, dynamic>? extracted,
    String? threadId,
  }) async {
    try {
      await _client
          .post(
            _callUri(sessionId, 'end'),
            headers: _headers,
            body: jsonEncode({
              'requester_id': requesterId,
              'final_status': finalStatus,
              'extracted': extracted,
              'thread_id': ?threadId,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Summary logging is non-critical for the caller.
    }
  }

  static bool _asksForHuman(String utterance) {
    final t = utterance.toLowerCase();
    return const [
      'human',
      'real person',
      'responder',
      'operator',
      'volunteer',
    ].any(t.contains);
  }

  /// Offline fallback (backend unreachable): basic keyword guidance only.
  String _localFallback(String utterance) {
    final lastMsg = utterance.toLowerCase();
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
