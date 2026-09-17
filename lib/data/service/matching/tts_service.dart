import 'package:flutter_tts/flutter_tts.dart';

class TTSService {
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;

  Future<void> init() async {
    await _tts.setLanguage("en-US");
    await _tts.setSpeechRate(0.42);
    await _tts.setPitch(1.05);
    await _tts.setVolume(1.0);
    await _tts.awaitSpeakCompletion(true);

    await _tts.setVoice({
      "name": "en-us-x-sfg#female_2-local",
      "locale": "en-US",
    });

    _tts.setStartHandler(() => _isSpeaking = true);
    _tts.setCompletionHandler(() => _isSpeaking = false);
    _tts.setCancelHandler(() => _isSpeaking = false);
  }

  Future<void> speak(String text) async {
    await stop();
    await _tts.speak(text);
  }

  Future<void> pause() async => _tts.pause();
  Future<void> stop() async => _tts.stop();

  bool get isSpeaking => _isSpeaking;

  void dispose() {
    _tts.stop();
  }
}

