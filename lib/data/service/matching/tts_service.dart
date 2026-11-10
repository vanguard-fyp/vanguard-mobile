import 'package:flutter_tts/flutter_tts.dart';

class TTSService {
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;
  bool _completed = false;
  int _spokenOffset = 0;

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
    _tts.setCompletionHandler(() {
      _isSpeaking = false;
      _completed = true;
    });
    _tts.setCancelHandler(() => _isSpeaking = false);
    // Where the voice is in the text, so a muted reply can resume from there.
    _tts.setProgressHandler((_, start, _, _) => _spokenOffset = start);
  }

  /// Reads [text] aloud. Returns true when it was read to the end, false when
  /// it was cut off (stop, mute, a new reply) or failed.
  Future<bool> speak(String text) async {
    await stop();
    _completed = false;
    _spokenOffset = 0;
    await _tts.speak(text);
    return _completed;
  }

  Future<void> pause() async => _tts.pause();
  Future<void> stop() async => _tts.stop();

  bool get isSpeaking => _isSpeaking;

  /// Character offset of the word being read when speech last stopped.
  int get spokenOffset => _spokenOffset;

  void dispose() {
    _tts.stop();
  }
}
