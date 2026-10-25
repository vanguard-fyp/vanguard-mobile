import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';

import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/guide_knowledge_service.dart';

enum EdgeAiPhase { checking, idle, downloadingEmbedder, downloadingChat, indexing }

class EdgeAiState {
  const EdgeAiState({
    this.phase = EdgeAiPhase.checking,
    this.support,
    this.chatInstalled = false,
    this.embedderInstalled = false,
    this.indexReady = false,
    this.progress = 0,
    this.error,
  });

  final EdgeAiPhase phase;
  final EdgeAiSupport? support;
  final bool chatInstalled;
  final bool embedderInstalled;
  final bool indexReady;

  /// 0–100 for the current download / indexing step.
  final int progress;
  final String? error;

  /// The phone can run the models and has enough memory to do so — the
  /// models are only fetched on such phones.
  bool get isCapable =>
      (support?.supported ?? false) && !(support?.lowMemory ?? true);

  /// Everything offline answers need is on the device.
  bool get isReady => chatInstalled && embedderInstalled && indexReady;

  bool get isPreparing =>
      phase != EdgeAiPhase.idle && phase != EdgeAiPhase.checking;

  /// Overall setup progress across both downloads and indexing, 0–100,
  /// weighted by size (the chat model is ~90% of the bytes).
  int get overallProgress => switch (phase) {
    EdgeAiPhase.downloadingEmbedder => (progress * 0.08).round(),
    EdgeAiPhase.downloadingChat => 8 + (progress * 0.9).round(),
    EdgeAiPhase.indexing => 98 + (progress * 0.02).round(),
    _ => isReady ? 100 : 0,
  };

  EdgeAiState copyWith({
    EdgeAiPhase? phase,
    EdgeAiSupport? support,
    bool? chatInstalled,
    bool? embedderInstalled,
    bool? indexReady,
    int? progress,
    String? error,
  }) {
    return EdgeAiState(
      phase: phase ?? this.phase,
      support: support ?? this.support,
      chatInstalled: chatInstalled ?? this.chatInstalled,
      embedderInstalled: embedderInstalled ?? this.embedderInstalled,
      indexReady: indexReady ?? this.indexReady,
      progress: progress ?? this.progress,
      error: error,
    );
  }
}

/// Keeps the on-device AI models installed, without asking the user.
///
/// On a capable phone (arm64, enough RAM) the missing models are downloaded
/// automatically — only over Wi-Fi, so ~2.8 GB never lands on mobile data —
/// and the guide index is built. A download interrupted by leaving the app or
/// losing Wi-Fi resumes when the app returns or Wi-Fi comes back. Phones
/// without enough memory never download; AI Assist keeps its basic fallback.
class EdgeAiCubit extends Cubit<EdgeAiState> with WidgetsBindingObserver {
  EdgeAiCubit(this._ai, this._knowledge, {Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity(),
      super(const EdgeAiState()) {
    WidgetsBinding.instance.addObserver(this);
    _netSub = _connectivity.onConnectivityChanged.listen((_) => _maybeStart());
  }

  final EdgeAiService _ai;
  final GuideKnowledgeService _knowledge;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  bool _starting = false;

  Future<void> refresh() async {
    final support = await _ai.checkSupport();
    final chat = support.supported && await _ai.isChatModelInstalled();
    final embedder = support.supported && _ai.isEmbedderInstalled();
    final index = embedder && await _knowledge.isIndexCurrent();
    if (isClosed) return;
    emit(state.copyWith(
      phase: EdgeAiPhase.idle,
      support: support,
      chatInstalled: chat,
      embedderInstalled: embedder,
      indexReady: index,
      progress: 0,
      error: state.error,
    ));
    await _maybeStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeStart();
  }

  /// Starts setup when the phone is capable, something is missing, nothing is
  /// running yet and the phone is on Wi-Fi (or ethernet).
  Future<void> _maybeStart() async {
    if (_starting ||
        isClosed ||
        !state.isCapable ||
        state.isReady ||
        state.isPreparing) {
      return;
    }
    // Set before any await: launch, resume and Wi-Fi events can race here.
    _starting = true;
    try {
      // Only the guide index is missing: no download needed.
      final needsDownload = !(state.chatInstalled && state.embedderInstalled);
      if (needsDownload) {
        final net = await _connectivity.checkConnectivity();
        if (!net.contains(ConnectivityResult.wifi) &&
            !net.contains(ConnectivityResult.ethernet)) {
          return;
        }
      }
      await _setUp();
    } finally {
      _starting = false;
    }
  }

  /// Downloads whatever is missing (small embedder first), then indexes the
  /// guides.
  Future<void> _setUp() async {
    try {
      if (!state.embedderInstalled) {
        emit(state.copyWith(phase: EdgeAiPhase.downloadingEmbedder, progress: 0));
        await _ai.installEmbedder(onProgress: _progress);
        emit(state.copyWith(embedderInstalled: true));
      }
      if (!state.chatInstalled) {
        emit(state.copyWith(phase: EdgeAiPhase.downloadingChat, progress: 0));
        await _ai.installChatModel(onProgress: _progress);
        emit(state.copyWith(chatInstalled: true));
      }
      emit(state.copyWith(phase: EdgeAiPhase.indexing, progress: 0));
      await _knowledge.ensureIndexed(
        onProgress: (done, total) => _progress((done * 100 / total).round()),
      );
      if (isClosed) return;
      emit(state.copyWith(phase: EdgeAiPhase.idle, indexReady: true, progress: 0));
    } catch (e) {
      // Retried on the next resume / Wi-Fi change, never in a tight loop.
      debugPrint('EdgeAiCubit: setup failed: $e');
      if (isClosed) return;
      emit(state.copyWith(
        phase: EdgeAiPhase.idle,
        progress: 0,
        error: e is DownloadException
            ? 'Offline AI download paused — it resumes on Wi-Fi.'
            : 'Offline AI setup failed: $e',
      ));
    }
  }

  void _progress(int p) {
    if (!isClosed) emit(state.copyWith(progress: p, error: state.error));
  }

  @override
  Future<void> close() async {
    WidgetsBinding.instance.removeObserver(this);
    await _netSub?.cancel();
    return super.close();
  }
}
