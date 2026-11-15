import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

class EdgeAiSupport {
  const EdgeAiSupport({
    required this.supported,
    this.reason,
    this.ramMb,
    this.lowMemory = false,
  });

  final bool supported;

  /// Why the device cannot run the models (null when [supported]).
  final String? reason;

  /// Total RAM in megabytes when the platform reports it.
  final int? ramMb;

  /// True when the device is below the recommended RAM: the models may load
  /// slowly or the OS may kill the app under memory pressure.
  final bool lowMemory;
}

/// On-device AI for offline use, built on flutter_edge_ai (LiteRT-LM).
///
/// Two models, both downloaded once over the network and kept on the device:
///  * Gemma 4 E2B — the chat model (text now; vision and function calling
///    later phases build on the same file).
///  * EmbeddingGemma 2 text 270M — turns guide passages and questions into
///    vectors for the offline Safety Guide search.
///
/// The models are process singletons owned by flutter_edge_ai; this service
/// only installs them and runs one generation at a time.
class EdgeAiService {
  EdgeAiService._();
  static final EdgeAiService instance = EdgeAiService._();

  // ── Model sources (public, ungated Hugging Face repos — no token) ─────────

  static const chatModelFile = 'gemma-4-E2B-it.litertlm';
  static const chatModelUrl =
      'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/'
      'resolve/main/$chatModelFile';
  static const chatModelSizeMb = 2600;

  /// Pinned revision: the RAG profile id below names these exact weights.
  static const embedderRevision = '9be6e8b90982095dc05c2bd162e4b954ee4dbac7';
  static const embedderUrl =
      'https://huggingface.co/litert-community/'
      'embeddinggemma-2-text-270m-litert-lm/resolve/$embedderRevision/'
      'embeddinggemma-2-text-270m.litertlm';
  static const embedderSizeMb = 236; // 165 MB bundle + 71 MB weight cache

  /// A "6 GB" phone reports about 5.5 GB of total RAM.
  static const _recommendedRamMb = 5500;

  /// Context window. Audio costs ~25 tokens per second of speech on top of
  /// the guide passages, so 4096 fits a 20 s recording and a full reply.
  static const _contextTokens = 4096;

  bool _initialized = false;
  InferenceChat? _activeChat;

  /// Registers the LiteRT-LM engine and embedding backend. Must run once in
  /// `main()` after the Flutter binding; failures (an unsupported device)
  /// leave the feature disabled instead of blocking app start.
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await FlutterEdgeAi.initialize(
        inferenceEngines: const [LiteRtLmEngine()],
        embeddingBackends: const [LiteRtEmbeddingBackend()],
      );
      _initialized = true;
    } catch (e) {
      debugPrint('EdgeAiService: initialize failed: $e');
    }
  }

  bool get isInitialized => _initialized;

  Future<EdgeAiSupport> checkSupport() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return const EdgeAiSupport(
        supported: false,
        reason: 'Offline AI is available on Android and iOS phones only.',
      );
    }
    if (!_initialized) {
      return const EdgeAiSupport(
        supported: false,
        reason: 'The on-device AI engine could not start on this device.',
      );
    }
    if (Platform.isAndroid) {
      final info = await DeviceInfoPlugin().androidInfo;
      if (!info.supported64BitAbis.contains('arm64-v8a')) {
        return const EdgeAiSupport(
          supported: false,
          reason:
              'This device does not have a 64-bit ARM processor, which the '
              'on-device AI needs. (Emulators are not supported — use a real '
              'phone.)',
        );
      }
      final ram = info.physicalRamSize;
      return EdgeAiSupport(
        supported: true,
        ramMb: ram,
        lowMemory: ram > 0 && ram < _recommendedRamMb,
      );
    }
    final ios = await DeviceInfoPlugin().iosInfo;
    final ram = ios.physicalRamSize;
    return EdgeAiSupport(
      supported: ios.isPhysicalDevice,
      reason: ios.isPhysicalDevice
          ? null
          : 'Use a real iPhone; the simulator cannot run the AI models.',
      ramMb: ram,
      lowMemory: ram > 0 && ram < _recommendedRamMb,
    );
  }

  // ── Install state ─────────────────────────────────────────────────────────

  Future<bool> isChatModelInstalled() async {
    if (!_initialized) return false;
    return FlutterEdgeAi.isModelInstalled(chatModelFile);
  }

  bool isEmbedderInstalled() =>
      _initialized && FlutterEdgeAi.hasActiveEmbedder();

  Future<void> installEmbedder({
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    var builder = FlutterEdgeAi.installEmbedder()
        .modelFromNetwork(embedderUrl)
        .withModelProgress(onProgress);
    if (cancelToken != null) builder = builder.withCancelToken(cancelToken);
    await builder.install();
  }

  Future<void> installChatModel({
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    var builder =
        FlutterEdgeAi.installModel(
              modelType: ModelType.gemma4,
              fileType: ModelFileType.litertlm,
            )
            .fromNetwork(chatModelUrl)
            .withProgress(onProgress);
    if (cancelToken != null) builder = builder.withCancelToken(cancelToken);
    await builder.install();
  }

  // ── Generation ────────────────────────────────────────────────────────────

  /// Streams the chat model's reply to [prompt], token by token.
  ///
  /// One conversation slot per model: starting a new generation closes the
  /// previous one, so callers should not run two at once.
  Stream<String> generate({
    required String prompt,
    String? systemInstruction,
    int maxOutputTokens = 512,
  }) async* {
    final model = await _model();
    final chat = await model.createChat(
      systemInstruction: systemInstruction,
      maxOutputTokens: maxOutputTokens,
    );
    _activeChat = chat;
    try {
      await chat.addQueryChunk(Message(text: prompt, isUser: true));
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) yield response.token;
      }
    } finally {
      if (identical(_activeChat, chat)) _activeChat = null;
      await chat.close();
    }
  }

  Future<InferenceModel> _model() => FlutterEdgeAi.getActiveModel(
    maxTokens: _contextTokens,
    supportAudio: true,
    supportImage: true,
    maxNumImages: 1,
    activationDataType: ActivationDataType.float32,
  );

  /// Transcribes a spoken question ([wav]: a whole 16 kHz mono WAV file,
  /// header included) on-device. Returns the words, or '' if none were heard.
  Future<String> transcribe(Uint8List wav) async {
    final model = await _model();
    final chat = await model.createChat(
      supportAudio: true,
      maxOutputTokens: 160,
    );
    _activeChat = chat;
    try {
      await chat.addQueryChunk(
        Message(
          text:
              'Transcribe this recording exactly as spoken, in its original '
              'language (English or Bahasa Melayu). Output only the spoken '
              'words. If nothing is said, output nothing.',
          isUser: true,
          audioBytes: wav,
        ),
      );
      final response = await chat.generateChatResponse();
      return switch (response) {
        TextResponse(:final token) => token.trim(),
        _ => '',
      };
    } finally {
      if (identical(_activeChat, chat)) _activeChat = null;
      await chat.close();
    }
  }

  /// Asks the model about a photo ([imageBytes] as picked: JPEG, PNG, HEIC…)
  /// and returns its whole reply. The photo is decoded by Flutter first —
  /// upright (EXIF applied), at most 1024 px, as PNG — since the engine
  /// ignores EXIF orientation and pays for full-size 12 MP decodes.
  Future<String> askAboutImage(
    Uint8List imageBytes, {
    required String prompt,
    int maxOutputTokens = 200,
  }) async {
    final png = await _uprightPng(imageBytes);
    final model = await _model();
    final chat = await model.createChat(
      supportImage: true,
      maxOutputTokens: maxOutputTokens,
    );
    _activeChat = chat;
    try {
      await chat.addQueryChunk(
        Message(text: prompt, isUser: true, imageBytes: png),
      );
      final response = await chat.generateChatResponse();
      return switch (response) {
        TextResponse(:final token) => token.trim(),
        _ => '',
      };
    } finally {
      if (identical(_activeChat, chat)) _activeChat = null;
      await chat.close();
    }
  }

  static Future<Uint8List> _uprightPng(Uint8List bytes) async {
    const maxSide = 1024;
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (w, h) => math.max(w, h) <= maxSide
          ? const ui.TargetImageSize()
          : w >= h
          ? const ui.TargetImageSize(width: maxSide)
          : const ui.TargetImageSize(height: maxSide),
    );
    final image = (await codec.getNextFrame()).image;
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      return png!.buffer.asUint8List();
    } finally {
      image.dispose();
      codec.dispose();
    }
  }

  /// Stops the reply currently being generated, if any.
  Future<void> stop() async {
    final chat = _activeChat;
    if (chat == null) return;
    try {
      await chat.stopGeneration();
    } catch (_) {}
  }

  // ── Storage ───────────────────────────────────────────────────────────────

  /// Size of the whole offline pack (chat model + embedder), for the UI.
  static const packSizeMb = chatModelSizeMb + embedderSizeMb;

  /// Deletes both models and anything an interrupted download left behind.
  /// Safe to call when nothing (or only part) is installed.
  Future<void> uninstallAll() async {
    if (!_initialized) return;
    await stop();
    try {
      if (await FlutterEdgeAi.isModelInstalled(chatModelFile)) {
        await FlutterEdgeAi.uninstallModel(chatModelFile);
      }
      await FlutterEdgeAi.clearActiveInferenceIdentity();
    } catch (e) {
      debugPrint('EdgeAiService: chat model uninstall failed: $e');
    }
    try {
      await FlutterEdgeAi.uninstallEmbedder();
    } catch (e) {
      debugPrint('EdgeAiService: embedder uninstall failed: $e');
    }
    await cleanupPartialDownloads();
  }

  /// Removes files with no installed model behind them (a cancelled or
  /// failed download). Returns how many files were deleted.
  Future<int> cleanupPartialDownloads() async {
    if (!_initialized) return 0;
    try {
      return await FlutterEdgeAi.cleanupStorage();
    } catch (e) {
      debugPrint('EdgeAiService: storage cleanup failed: $e');
      return 0;
    }
  }
}
