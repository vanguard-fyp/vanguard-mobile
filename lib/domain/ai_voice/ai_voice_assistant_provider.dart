import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/service/matching/ai_voice_service.dart';
import 'package:vanguard_mobile/data/service/matching/tts_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

class AIAssistantCubit extends Cubit<AIAssistantState> {
  AIAssistantCubit() : super(const AIAssistantState()) {
    _init();
  }

  final SpeechToText _stt = SpeechToText();
  final AIVoiceService _ai = AIVoiceService();
  final TTSService _tts = TTSService();

  bool _isListening = false;
  bool _sttInitialized = false;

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
      const welcome = "Hi, I'm Vanguard AI Assistant. How can I assist you with emergency response or safety guidance?";
      emit(state.copyWith(
        messages: [AIChatMessage(role: 'assistant', content: welcome)],
        status: AIAssistantStatus.idle,
      ));
    } catch (_) {
      emit(state.copyWith(status: AIAssistantStatus.idle));
    }
  }

  Future<void> sendTextMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    try {
      await _tts.stop();
    } catch (_) {}
    _isListening = false;

    final updatedMessages = [
      ...state.messages,
      AIChatMessage(role: 'user', content: trimmed),
    ];

    emit(state.copyWith(
      status: AIAssistantStatus.thinking,
      messages: updatedMessages,
    ));

    try {
      final reply = await _ai.askAI(updatedMessages);

      final newMessages = [
        ...updatedMessages,
        AIChatMessage(role: 'assistant', content: reply),
      ];

      emit(state.copyWith(
        messages: newMessages,
        status: AIAssistantStatus.speaking,
      ));

      try {
        await _tts.speak(reply);
      } catch (_) {}

      emit(state.copyWith(status: AIAssistantStatus.idle));
    } catch (e) {
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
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

          final updatedMessages = [
            ...state.messages,
            AIChatMessage(role: 'user', content: text),
          ];

          emit(state.copyWith(
            status: AIAssistantStatus.thinking,
            messages: updatedMessages,
          ));

          try {
            final reply = await _ai.askAI(updatedMessages);

            final newMessages = [
              ...updatedMessages,
              AIChatMessage(role: 'assistant', content: reply),
            ];

            emit(state.copyWith(
              messages: newMessages,
              status: AIAssistantStatus.speaking,
            ));

            try {
              await _tts.speak(reply);
            } catch (_) {}

            emit(state.copyWith(status: AIAssistantStatus.idle));
          } catch (e) {
            emit(state.copyWith(
              status: AIAssistantStatus.idle,
              error: e.toString(),
            ));
          }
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
