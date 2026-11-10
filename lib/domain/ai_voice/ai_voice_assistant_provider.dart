import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/offline_assistant_service.dart';
import 'package:vanguard_mobile/data/service/matching/ai_voice_service.dart';
import 'package:vanguard_mobile/data/service/matching/tts_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

class AIAssistantCubit extends Cubit<AIAssistantState> {
  /// [offlineReady] reports whether the on-device models are installed
  /// ([EdgeAiState.isReady]); when they are, replies fall back to on-device
  /// guide answers instead of canned keyword tips whenever the server is
  /// unreachable.
  AIAssistantCubit({bool Function()? offlineReady, Connectivity? connectivity})
    : _offlineReady = offlineReady ?? (() => false),
      _connectivity = connectivity ?? Connectivity(),
      super(const AIAssistantState()) {
    _init();
  }

  static const _welcome =
      "Hi, I'm Vanguard AI Assistant. How can I assist you with emergency response or safety guidance?";

  final SpeechToText _stt = SpeechToText();
  final AIVoiceService _ai = AIVoiceService();
  final TTSService _tts = TTSService();
  final OfflineAssistantService _offline = OfflineAssistantService();
  final bool Function() _offlineReady;
  final Connectivity _connectivity;
  final AudioRecorder _recorder = AudioRecorder();
  bool _recordingOffline = false;

  /// Offline voice is recording (tap again to finish); online voice uses the
  /// phone's recogniser, which ends by itself.
  bool get isRecordingOffline => _recordingOffline;
  Timer? _recordingCap;

  bool _isListening = false;
  bool _sttInitialized = false;

  /// Backend call-agent session key: the voice room's `room_id` when the call
  /// came from matching, otherwise a local id for the Home "AI Assist" entry.
  String? _sessionId;
  String? _requesterId;
  Map<String, dynamic> _extracted = const {};

  /// Turns answered on-device while there was no network. The backend never
  /// saw them, so they ride along with the first message once back online.
  final List<({String caller, String reply})> _pendingOffline = [];
  static const _maxCarriedTurns = 6;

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
          _isListening = false;
          emit(state.copyWith(
            status: AIAssistantStatus.idle,
            error: _speechErrorMessage(err.errorMsg),
          ));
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
    // Each call starts with the speaker on (matches the page's default).
    _voiceMuted = false;
    _dropUnread();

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
    // A fresh call has no offline history (a resumed one keeps it).
    _pendingOffline.clear();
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
  /// [allowStale] (offline only) falls back to an older last-known fix rather
  /// than none; the online backend keeps the original behaviour.
  Future<Position?> _callerPosition({bool allowStale = false}) async {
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
      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
      } catch (_) {
        // No fresh fix in time (GPS indoors / cold start offline): offline,
        // an older fix still beats no location for "nearest shelter".
        return allowStale ? last : null;
      }
    } catch (_) {
      return null;
    }
  }

  Future<void> sendTextMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _dropUnread();
    try {
      await _tts.stop();
    } catch (_) {}
    _isListening = false;

    await _respond(trimmed);
  }

  /// The AI Assist speaker button: when muted, replies are shown but not
  /// read aloud, and any reply being read stops at once. Unmuting reads the
  /// latest reply's unread part, from the start of the sentence it stopped
  /// in, unless the caller has already moved on (new message, mic, call end).
  bool _voiceMuted = false;
  bool get isVoiceMuted => _voiceMuted;

  /// The part of the latest reply not yet read aloud; null when it was read
  /// to the end or the conversation has moved on.
  String? _unread;

  /// Forget the unread reply: the caller sent something new or the call ended.
  void _dropUnread() => _unread = null;

  Future<void> setVoiceMuted(bool muted) async {
    if (muted == _voiceMuted) return;
    _voiceMuted = muted;
    if (muted) {
      try {
        await _tts.stop();
      } catch (_) {}
      return;
    }
    // Unmuted: carry on with the reply, but never over the microphone or
    // while the next answer is being worked out.
    final rest = _unread;
    if (rest == null || isClosed || _isListening) return;
    if (state.status == AIAssistantStatus.thinking ||
        state.status == AIAssistantStatus.listening) {
      return;
    }
    emit(state.copyWith(status: AIAssistantStatus.speaking));
    await _speakText(rest);
    if (!isClosed && !_voiceMuted && _unread == null &&
        state.status == AIAssistantStatus.speaking) {
      emit(state.copyWith(status: AIAssistantStatus.idle));
    }
  }

  Future<void> _speak(String text) async {
    // Never read Markdown markers ("star star") aloud.
    final plain = AiMarkdown.plain(text).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (plain.isEmpty) return;
    _unread = plain;
    if (_voiceMuted) return; // kept for when the speaker is turned back on
    await _speakText(plain);
  }

  Future<void> _speakText(String plain) async {
    bool finished;
    try {
      finished = await _tts.speak(plain);
    } catch (_) {
      finished = false;
    }
    if (!identical(_unread, plain)) return; // superseded meanwhile
    if (finished) {
      _unread = null;
    } else if (_voiceMuted) {
      _unread = resumeFrom(plain, _tts.spokenOffset);
    } else {
      _unread = null; // stopped for another reason (mic, new message)
    }
  }

  /// [text] from the start of the sentence holding [offset], so a resumed
  /// reply restarts at a natural point instead of mid-word.
  @visibleForTesting
  static String resumeFrom(String text, int offset) {
    if (offset <= 0 || offset >= text.length) return text;
    var start = 0;
    for (final m in RegExp(r'[.!?]\s+').allMatches(text)) {
      if (m.end > offset) break;
      start = m.end;
    }
    final rest = text.substring(start).trim();
    return rest.isEmpty ? text : rest;
  }

  /// False only when the phone reports no network at all (airplane mode, no
  /// signal) — then the server is skipped instead of waiting for a timeout.
  Future<bool> _hasNetwork() async {
    try {
      final net = await _connectivity.checkConnectivity();
      return !(net.length == 1 && net.first == ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  /// Sends the caller's [text] to the call agent, then shows and speaks the
  /// reply. Only when the phone has no network at all (and the offline
  /// models are installed) does it answer on-device instead.
  Future<void> _respond(String text) async {
    final history = state.messages;
    final updatedMessages = [
      ...history,
      AIChatMessage(role: 'user', content: text),
    ];

    emit(state.copyWith(
      status: AIAssistantStatus.thinking,
      messages: updatedMessages,
    ));

    if (_offlineReady() && !await _hasNetwork()) {
      await _respondOnDevice(text, history, updatedMessages);
      return;
    }

    try {
      _sessionId ??= 'ai-assist-${DateTime.now().millisecondsSinceEpoch}';
      final position = await _callerPosition();
      final carried = _pendingOffline.length;
      final turn = await _ai.sendTurn(
        _sessionId!,
        _withOfflineContext(text),
        threadId: _threadId,
        lat: position?.latitude,
        lng: position?.longitude,
      );
      // Online mode is the original flow, untouched by the on-device AI:
      // backend reply, its places and its human handover — or, if the
      // backend fails, the service's own keyword fallback (which still hands
      // over when the caller asks for a person).
      // The backend has the offline turns now; keep them if it was not
      // actually reached, so the next message tries again.
      if (turn.fromBackend && carried > 0) {
        _pendingOffline.removeRange(0, carried);
      }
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

      await _speak(turn.reply);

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

  void _rememberOffline(String caller, String reply) {
    _pendingOffline.add((caller: caller, reply: reply));
    if (_pendingOffline.length > _maxCarriedTurns) _pendingOffline.removeAt(0);
  }

  /// [text] as sent to the backend: on the first message after an offline
  /// stretch, prefixed with what was said meanwhile so the call agent (and
  /// the details it extracts for a responder handover) has the full story.
  /// The chat bubble still shows only what the caller typed or said.
  String _withOfflineContext(String text) {
    if (_pendingOffline.isEmpty) return text;
    String clip(String s) {
      final flat = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      return flat.length <= 240 ? flat : '${flat.substring(0, 240)}…';
    }

    final lines = [
      for (final t in _pendingOffline) ...[
        'Caller: ${clip(t.caller)}',
        'Vanguard AI (offline, on the phone): ${clip(t.reply)}',
      ],
    ];
    return '[Context: the caller had no internet for a while and talked to '
        'the on-device assistant. That conversation:\n'
        '${lines.join('\n')}\n'
        'End of offline conversation.]\n\n'
        'Caller now says: $text';
  }

  /// Answers [text] with the on-device model, grounded on the bundled safety
  /// guides; the reply streams into the caption, then is spoken.
  Future<void> _respondOnDevice(
    String text,
    List<AIChatMessage> history,
    List<AIChatMessage> updatedMessages,
  ) async {
    try {
      // GPS works without internet; nearest places come from the facility
      // list saved the last time the phone was online.
      // Asking for a person with no network: no responder can be reached,
      // so say so plainly instead of answering something else.
      if (AIVoiceService.asksForHuman(text)) {
        const reply =
            "You're offline, so I can't connect you to a person right now. "
            'If you are in danger, call 999.';
        emit(state.copyWith(
          messages: [
            ...updatedMessages,
            AIChatMessage(role: 'assistant', content: reply, onDevice: true),
          ],
          status: AIAssistantStatus.speaking,
        ));
        _rememberOffline(text, reply);
        await _speak(reply);
        emit(state.copyWith(status: AIAssistantStatus.idle));
        return;
      }
      final position = await _callerPosition(allowStale: true);
      final plan = await _offline.prepare(
        text,
        history: history,
        lat: position?.latitude,
        lng: position?.longitude,
      );
      final seen = <String>{};
      var reply = AIChatMessage(
        role: 'assistant',
        content: '',
        onDevice: true,
        places: plan.places,
        // A places-only answer is not drawn from the guides.
        sources: plan.placesOnly
            ? const []
            : [
                for (final p in plan.passages)
                  if (seen.add(p.source.label)) p.source.label,
              ],
      );
      final buffer = StringBuffer();
      // "Nearest shelter?" is a lookup: answer with the saved places only.
      if (!plan.placesOnly) {
        await for (final token in _offline.reply(plan)) {
          if (isClosed) return;
          buffer.write(token);
          reply = reply.copyWith(content: buffer.toString());
          emit(state.copyWith(messages: [...updatedMessages, reply]));
        }
      }
      // Nearby places are facts from saved data, written by the app — the
      // model is never trusted to name one.
      final spoken = [
        buffer.toString().trim(),
        ?plan.placesNote,
      ].where((s) => s.isNotEmpty).join('\n\n');
      if (spoken.isEmpty) throw StateError('empty on-device reply');

      emit(state.copyWith(
        messages: [...updatedMessages, reply.copyWith(content: spoken)],
        status: AIAssistantStatus.speaking,
      ));
      _rememberOffline(text, spoken);
      await _speak(spoken);
      emit(state.copyWith(status: AIAssistantStatus.idle));
    } catch (_) {
      if (isClosed) return;
      // On-device answer failed: keyword guidance from the voice service.
      final turn = await _ai.sendTurn(_sessionId ?? 'offline', text);
      emit(state.copyWith(
        messages: [
          ...updatedMessages,
          AIChatMessage(role: 'assistant', content: turn.reply),
        ],
        status: AIAssistantStatus.speaking,
      ));
      _rememberOffline(text, turn.reply);
      await _speak(turn.reply);
      emit(state.copyWith(status: AIAssistantStatus.idle));
    }
  }

  /// Speech-recogniser errors as something the caller can act on. Android's
  /// recogniser is a network service on most phones.
  static String _speechErrorMessage(String code) => switch (code) {
    'error_network' ||
    'error_network_timeout' ||
    'error_server' ||
    'error_server_disconnected' ||
    'error_language_unavailable' ||
    'error_language_not_supported' =>
      'Voice input needs the internet on this phone. Type your message instead.',
    'error_no_match' || 'error_speech_timeout' =>
      "I didn't catch that. Tap the mic and try again.",
    'error_permission' || 'error_insufficient_permissions' =>
      'Allow microphone access to talk to Vanguard AI.',
    _ => 'Voice input stopped. Tap the mic to try again, or type instead.',
  };

  // ── Offline voice: record, then let Gemma 4 transcribe on-device ─────────

  static const _maxRecording = Duration(seconds: 20);

  Future<void> _startOfflineRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        emit(state.copyWith(
          status: AIAssistantStatus.idle,
          error: 'Allow microphone access to talk to Vanguard AI.',
        ));
        return;
      }
      final dir = await getTemporaryDirectory();
      await _recorder.start(
        // Gemma 4 takes a whole 16 kHz mono WAV file.
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: p.join(dir.path, 'ai_assist_question.wav'),
      );
      _isListening = true;
      _recordingOffline = true;
      _recordingCap?.cancel();
      _recordingCap = Timer(_maxRecording, () {
        if (_recordingOffline) _finishOfflineRecording();
      });
      emit(state.copyWith(status: AIAssistantStatus.listening));
    } catch (_) {
      _isListening = false;
      _recordingOffline = false;
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        error: 'Microphone not available. Please type your message.',
      ));
    }
  }

  Future<void> _finishOfflineRecording() async {
    _recordingCap?.cancel();
    _isListening = false;
    _recordingOffline = false;
    emit(state.copyWith(status: AIAssistantStatus.thinking));
    try {
      final path = await _recorder.stop();
      if (path == null) throw StateError('no recording');
      final wav = await File(path).readAsBytes();
      final text = await EdgeAiService.instance.transcribe(wav);
      if (isClosed) return;
      if (text.isEmpty) {
        emit(state.copyWith(
          status: AIAssistantStatus.idle,
          error: "I didn't catch that. Tap the mic and try again.",
        ));
        return;
      }
      await _respond(text);
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(
        status: AIAssistantStatus.idle,
        error: "Couldn't understand the recording. Please type your message.",
      ));
    }
  }

  Future<void> toggleListening() async {
    if (_isListening) {
      // Offline: the tap ends the question; it is then transcribed.
      if (_recordingOffline) {
        await _finishOfflineRecording();
        return;
      }
      try {
        await _stt.stop();
      } catch (_) {}
      _isListening = false;
      emit(state.copyWith(status: AIAssistantStatus.idle));
      return;
    }

    // stop speaking before listening; the caller has moved on
    _dropUnread();
    try {
      await _tts.stop();
    } catch (_) {}

    // No network: the phone's recogniser would fail, so record instead and
    // let the on-device model listen.
    final online = await _hasNetwork();
    if (!online && _offlineReady()) {
      await _startOfflineRecording();
      return;
    }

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
        // Online: the phone's normal (Google) recogniser, exactly as before.
        // Offline without the AI models: try local recognition, which works
        // on phones with downloaded language packs.
        listenOptions: online ? null : SpeechListenOptions(onDevice: true),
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
    _dropUnread();
    try {
      await _offline.stop();
    } catch (_) {}
    if (_recordingOffline) {
      _recordingCap?.cancel();
      _recordingOffline = false;
      _isListening = false;
      try {
        await _recorder.cancel();
      } catch (_) {}
    }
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
