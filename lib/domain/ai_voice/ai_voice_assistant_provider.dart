import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:vanguard_mobile/data/model/ai_chat_message.dart';
import 'package:vanguard_mobile/data/service/ai_voice_service.dart';
import 'package:vanguard_mobile/data/service/tts_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

class AIAssistantCubit extends Cubit<AIAssistantState> {
  AIAssistantCubit() : super(const AIAssistantState()) {
    _init();
  }
  final SpeechToText _stt = SpeechToText();
  final AIVoiceService _ai = AIVoiceService();
  final TTSService _tts = TTSService();

  bool _isListening = false;

  Future<void> _init() async {
    await _stt.initialize();
    await _tts.init();

    await _speak(
      "Hi, I'm Vanguard AI. How can I help you?",
    );
  }

  Future<void> toggleListening() async {
    if (_isListening) {
      await _stt.stop();
      _isListening = false;
      emit(state.copyWith(status: AIAssistantStatus.idle));
      return;
    }

    // stop speaking before listening
    await _tts.stop();

    _isListening = true;
    emit(state.copyWith(status: AIAssistantStatus.listening));

    await _stt.listen(onResult: (result) async {
      if (!result.finalResult) return;

      _isListening = false;
      final text = result.recognizedWords;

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

        await _tts.speak(reply);

        emit(state.copyWith(status: AIAssistantStatus.idle));
      } catch (e) {
        emit(state.copyWith(
          status: AIAssistantStatus.error,
          error: e.toString(),
        ));
      }
    });
  }

  Future<void> pauseAI() async {
    await _stt.stop();
    await _tts.pause();
    _isListening = false;
    emit(state.copyWith(status: AIAssistantStatus.paused));
  }

  Future<void> disposeAI() async {
    await _stt.stop();
    await _tts.stop();
    _tts.dispose();
  }

  Future<void> _speak(String text) async {
    emit(state.copyWith(status: AIAssistantStatus.speaking));
    await _tts.speak(text);
    emit(state.copyWith(status: AIAssistantStatus.idle));
  }
}
