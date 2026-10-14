import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/matching/ai_voice_service.dart';
import 'package:vanguard_mobile/data/service/matching/tts_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

class AIAssistantCubit extends Cubit<AIAssistantState> {
  AIAssistantCubit() : super(const AIAssistantState()) {
    _init();
  }

  static const _welcome =
      "Hi, I'm Vanguard AI Assistant. How can I assist you with emergency response or safety guidance?";

  final SpeechToText _stt = SpeechToText();
  final AIVoiceService _ai = AIVoiceService();
  final TTSService _tts = TTSService();

  bool _isListening = false;
  bool _sttInitialized = false;

  /// Backend call-agent session key: the voice room's `room_id` when the call
  /// came from matching, otherwise a local id for the Home "AI Assist" entry.
  String? _sessionId;
  String? _requesterId;
  Map<String, dynamic> _extracted = const {};

  /// Backend conversation id. Usually the room id; when the caller comes back
  /// within [_resumeWindow] (e.g. "Back to AI Assist" after asking for a
  /// human) it is the earlier conversation's id, so the AI keeps the context
  /// and the caller does not have to repeat themselves.
  String? _threadId;
  static const _resumeWindow = Duration(minutes: 30);
  _EndedSession? _lastSession;

  Future<void> _init() async {
    try {
      _sttInitialized = await _stt.initialize(
        onError: (err) {
          emit(state.copyWith(status: AIAssistantStatus.idle));
        },
      );
    } catch (_) {
      _sttInitialized = false;
    }

    try {
      await _tts.init();
      emit(state.copyWith(
        messages: [AIChatMessage(role: 'assistant', content: _welcome)],
        status: AIAssistantStatus.idle,
      ));
    } catch (_) {
      emit(state.copyWith(status: AIAssistantStatus.idle));
    }
  }

  /// Starts a fresh AI call. The cubit is app-wide, so each call resets the
  /// transcript and binds a new backend session.
  void startSession({VoiceRoom? room}) {
    _sessionId =
        room?.roomId ?? 'ai-assist-${DateTime.now().millisecondsSinceEpoch}';
    try {
      _requesterId =
          room?.requesterId ?? Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      _requesterId = room?.requesterId;
    }
    _isListening = false;

    final last = _lastSession;
    if (last != null &&
        last.requesterId == _requesterId &&
        DateTime.now().difference(last.endedAt) < _resumeWindow) {
      // Resume: same backend conversation, earlier transcript kept.
      _threadId = last.threadId;
      _extracted = last.extracted;
      emit(AIAssistantState(
        messages: [
          ...last.messages,
          AIChatMessage(
            role: 'assistant',
            content:
                "Welcome back. I still have what you told me earlier. What's happening now?",
          ),
        ],
      ));
      return;
    }

    _threadId = _sessionId;
    _extracted = const {};
    emit(AIAssistantState(
      messages: [AIChatMessage(role: 'assistant', content: _welcome)],
    ));
  }

  /// Forget the earlier conversation (the next call starts fresh).
  void forgetLastSession() => _lastSession = null;

  /// Ends the call: stops audio and lets the backend write the call summary.
  /// Safe to call more than once; only the first call reaches the backend.
  Future<void> endSession({String finalStatus = 'completed'}) async {
    final sessionId = _sessionId;
    _sessionId = null;
    await disposeAI();
    if (sessionId != null) {
      _lastSession = _EndedSession(
        threadId: _threadId ?? sessionId,
        requesterId: _requesterId,
        messages: List.of(state.messages),
        extracted: _extracted,
        endedAt: DateTime.now(),
      );
      await _ai.endCall(
        sessionId,
        requesterId: _requesterId,
        finalStatus: finalStatus,
        extracted: _extracted.isEmpty ? null : _extracted,
        threadId: _threadId,
      );
    }
  }

  /// Caller asked for a human: record the handover, then close the AI session.
  /// The caller is re-queued for a human responder by the matching flow.
  Future<void> handOverToHuman() async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    await _ai.requestHandover(
      sessionId,
      requesterId: _requesterId,
      extracted: _extracted.isEmpty ? null : _extracted,
      threadId: _threadId,
    );
    await endSession(finalStatus: 'handed_over');
  }

  /// The caller's position for nearby-place questions: a recent last-known fix
  /// straight away, otherwise a fresh fix within a few seconds. Null when
  /// location is off or not allowed (the AI then asks where they are).
  Future<Position?> _callerPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null &&
          DateTime.now().difference(last.timestamp) <
              const Duration(minutes: 5)) {
        return last;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> sendTextMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    try {
      await _tts.stop();
    } catch (_) {}
    _isListening = false;

    await _respond(trimmed);
  }

  /// Sends the caller's [text] to the call agent, then shows and speaks the reply.
  Future<void> _respond(String text) async {
    final updatedMessages = [
      ...state.messages,
      AIChatMessage(role: 'user', content: text),
    ];

    emit(state.copyWith(
      status: AIAssistantStatus.thinking,
      messages: updatedMessages,
    ));

    try {
      _sessionId ??= 'ai-assist-${DateTime.now().millisecondsSinceEpoch}';
      final position = await _callerPosition();
      final turn = await _ai.sendTurn(
        _sessionId!,
        text,
        threadId: _threadId,
        lat: position?.latitude,
        lng: position?.longitude,
      );
      if (turn.extracted.isNotEmpty) {
        _extracted = {
          ..._extracted,
          for (final e in turn.extracted.entries)
            if (e.value != null) e.key: e.value,
        };
      }

      emit(state.copyWith(
        messages: [
          ...updatedMessages,
          AIChatMessage(
            role: 'assistant',
            content: turn.reply,
            places: turn.places,
          ),
        ],
        status: AIAssistantStatus.speaking,
      ));

      try {
        await _tts.speak(turn.reply.replaceAll(RegExp(r'\s+'), ' '));
      } catch (_) {}

      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        handoverRequested: turn.handoverSuggested,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        error: e.toString(),
      ));
    }
  }

  Future<void> toggleListening() async {
    if (_isListening) {
      try {
        await _stt.stop();
      } catch (_) {}
      _isListening = false;
      emit(state.copyWith(status: AIAssistantStatus.idle));
      return;
    }

    // stop speaking before listening
    try {
      await _tts.stop();
    } catch (_) {}

    if (!_sttInitialized) {
      try {
        _sttInitialized = await _stt.initialize();
      } catch (_) {}
    }

    if (!_sttInitialized) {
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        error: 'Microphone not available. Please use text chat.',
      ));
      return;
    }

    _isListening = true;
    emit(state.copyWith(status: AIAssistantStatus.listening));

    try {
      await _stt.listen(
        onResult: (result) async {
          if (!result.finalResult) return;

          _isListening = false;
          final text = result.recognizedWords;
          if (text.trim().isEmpty) {
            emit(state.copyWith(status: AIAssistantStatus.idle));
            return;
          }

          await _respond(text.trim());
        },
      );
    } catch (e) {
      _isListening = false;
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        error: 'Speech input unavailable. Please type your message.',
      ));
    }
  }

  Future<void> pauseAI() async {
    try {
      await _stt.stop();
      await _tts.pause();
    } catch (_) {}
    _isListening = false;
    emit(state.copyWith(status: AIAssistantStatus.paused));
  }

  Future<void> disposeAI() async {
    try {
      await _stt.stop();
      await _tts.stop();
      _tts.dispose();
    } catch (_) {}
  }
}

/// What is kept from an ended AI call so a quick return can resume it.
class _EndedSession {
  const _EndedSession({
    required this.threadId,
    required this.requesterId,
    required this.messages,
    required this.extracted,
    required this.endedAt,
  });

  final String threadId;
  final String? requesterId;
  final List<AIChatMessage> messages;
  final Map<String, dynamic> extracted;
  final DateTime endedAt;
}
