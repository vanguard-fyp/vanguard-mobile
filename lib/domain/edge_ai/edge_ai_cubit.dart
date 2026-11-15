import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/guide_knowledge_service.dart';

enum EdgeAiPhase {
  checking,
  idle,
  downloadingEmbedder,
  downloadingChat,
  indexing,
  removing,
}

class EdgeAiState {
  const EdgeAiState({
    this.phase = EdgeAiPhase.checking,
    this.support,
    this.optedIn = false,
    this.waitingForWifi = false,
    this.chatInstalled = false,
    this.embedderInstalled = false,
    this.indexReady = false,
    this.progress = 0,
    this.error,
  });

  final EdgeAiPhase phase;
  final EdgeAiSupport? support;

  /// The user chose to download the offline AI pack. Nothing is downloaded
  /// until they do.
  final bool optedIn;

  /// Opted in, but the download waits for Wi-Fi (never on mobile data).
  final bool waitingForWifi;

  final bool chatInstalled;
  final bool embedderInstalled;
  final bool indexReady;

  /// 0–100 for the current download / indexing step.
  final int progress;
  final String? error;

  /// The phone can run the models and has enough memory to do so — the pack
  /// is only offered on such phones.
  bool get isCapable =>
      (support?.supported ?? false) && !(support?.lowMemory ?? true);

  /// Everything offline answers need is on the device.
  bool get isReady => chatInstalled && embedderInstalled && indexReady;

  /// Something of the pack is on the device (fully or partly installed).
  bool get hasAnyInstalled => chatInstalled || embedderInstalled;

  bool get isRemoving => phase == EdgeAiPhase.removing;

  /// Downloading or indexing.
  bool get isPreparing =>
      phase != EdgeAiPhase.idle &&
      phase != EdgeAiPhase.checking &&
      phase != EdgeAiPhase.removing;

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
    bool? optedIn,
    bool? waitingForWifi,
    bool? chatInstalled,
    bool? embedderInstalled,
    bool? indexReady,
    int? progress,
    String? error,
  }) {
    return EdgeAiState(
      phase: phase ?? this.phase,
      support: support ?? this.support,
      optedIn: optedIn ?? this.optedIn,
      waitingForWifi: waitingForWifi ?? this.waitingForWifi,
      chatInstalled: chatInstalled ?? this.chatInstalled,
      embedderInstalled: embedderInstalled ?? this.embedderInstalled,
      indexReady: indexReady ?? this.indexReady,
      progress: progress ?? this.progress,
      error: error,
    );
  }
}

/// Remembers whether the user chose to download the offline AI pack.
abstract class OfflineAiPreference {
  /// null = never decided.
  Future<bool?> load();
  Future<void> save(bool optedIn);
}

class SharedPrefsOfflineAiPreference implements OfflineAiPreference {
  const SharedPrefsOfflineAiPreference();

  static const _key = 'edge_ai.pack_opted_in';

  @override
  Future<bool?> load() async =>
      (await SharedPreferences.getInstance()).getBool(_key);

  @override
  Future<void> save(bool optedIn) async =>
      (await SharedPreferences.getInstance()).setBool(_key, optedIn);
}

/// The optional "Offline AI pack" (~2.8 GB): chat model + embedder + guide
/// index.
///
/// Nothing is downloaded until the user taps Download ([download]). After
/// that the download runs only on Wi-Fi and resumes by itself when the app
/// returns or Wi-Fi comes back. [cancel] stops it and deletes what was
/// fetched so far; [remove] deletes an installed pack. Phones that cannot run
/// the models are never offered it; AI Assist keeps its online answers.
class EdgeAiCubit extends Cubit<EdgeAiState> with WidgetsBindingObserver {
  EdgeAiCubit(
    this._ai,
    this._knowledge, {
    Connectivity? connectivity,
    OfflineAiPreference preference = const SharedPrefsOfflineAiPreference(),
  }) : _connectivity = connectivity ?? Connectivity(),
       _preference = preference, // ignore: prefer_initializing_formals — a private named parameter is not allowed
       super(const EdgeAiState()) {
    WidgetsBinding.instance.addObserver(this);
    _netSub = _connectivity.onConnectivityChanged.listen((_) => _maybeStart());
  }

  final EdgeAiService _ai;
  final GuideKnowledgeService _knowledge;
  final Connectivity _connectivity;
  final OfflineAiPreference _preference;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  bool _starting = false;
  CancelToken? _cancelToken;
  Future<void>? _setup;

  Future<void> refresh() async {
    final support = await _ai.checkSupport();
    final chat = support.supported && await _ai.isChatModelInstalled();
    final embedder = support.supported && _ai.isEmbedderInstalled();
    final index = embedder && await _knowledge.isIndexCurrent();

    // Phones that downloaded the pack before it became opt-in keep it.
    var optedIn = await _preference.load();
    if (optedIn == null && (chat || embedder)) {
      optedIn = true;
      await _preference.save(true);
    }
    // Not wanted: delete leftovers of an interrupted or cancelled download.
    if (optedIn != true && support.supported) {
      await _ai.cleanupPartialDownloads();
    }

    if (isClosed) return;
    emit(state.copyWith(
      phase: EdgeAiPhase.idle,
      support: support,
      optedIn: optedIn ?? false,
      chatInstalled: chat,
      embedderInstalled: embedder,
      indexReady: index,
      progress: 0,
      error: state.error,
    ));
    await _maybeStart();
  }

  /// The user asked for the offline AI pack. Starts now on Wi-Fi, otherwise
  /// as soon as Wi-Fi is available.
  Future<void> download() async {
    if (isClosed || !state.isCapable || state.isPreparing || state.isRemoving) {
      return;
    }
    await _preference.save(true);
    emit(state.copyWith(optedIn: true));
    await _maybeStart();
  }

  /// Stops a running (or Wi-Fi-waiting) download and deletes everything
  /// fetched so far, so a cancelled download leaves nothing behind.
  Future<void> cancel() async {
    if (!state.optedIn && !state.isPreparing) return;
    await _preference.save(false);
    if (isClosed) return;
    emit(state.copyWith(optedIn: false, waitingForWifi: false));
    _cancelToken?.cancel('Cancelled by the user');
    await _setup;
    await _removeAll();
  }

  /// Deletes the installed pack (models, guide index, leftovers).
  Future<void> remove() async {
    if (state.isPreparing) return cancel();
    await _preference.save(false);
    await _removeAll();
  }

  Future<void> _removeAll() async {
    if (isClosed) return;
    emit(state.copyWith(phase: EdgeAiPhase.removing, optedIn: false, progress: 0));
    try {
      await _ai.uninstallAll();
      await _knowledge.forgetIndex();
    } catch (e) {
      debugPrint('EdgeAiCubit: remove failed: $e');
    }
    if (isClosed) return;
    emit(state.copyWith(
      phase: EdgeAiPhase.idle,
      optedIn: false,
      waitingForWifi: false,
      chatInstalled: false,
      embedderInstalled: false,
      indexReady: false,
      progress: 0,
    ));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeStart();
  }

  /// Starts setup when the user opted in, the phone is capable, something is
  /// missing, nothing is running yet and the phone is on Wi-Fi (or ethernet).
  Future<void> _maybeStart() async {
    if (_starting ||
        isClosed ||
        !state.optedIn ||
        !state.isCapable ||
        state.isReady ||
        state.isPreparing ||
        state.isRemoving) {
      return;
    }
    // Set before any await: launch, resume and Wi-Fi events can race here.
    _starting = true;
    try {
      // Only the guide index is missing: no download needed.
      final needsDownload = !(state.chatInstalled && state.embedderInstalled);
      if (needsDownload) {
        final net = await _connectivity.checkConnectivity();
        final onWifi = net.contains(ConnectivityResult.wifi) ||
            net.contains(ConnectivityResult.ethernet);
        if (isClosed) return;
        if (state.waitingForWifi != !onWifi) {
          emit(state.copyWith(waitingForWifi: !onWifi, error: state.error));
        }
        if (!onWifi) return;
      }
      _setup = _setUp();
      await _setup;
    } finally {
      _starting = false;
    }
  }

  /// Downloads whatever is missing (small embedder first), then indexes the
  /// guides.
  Future<void> _setUp() async {
    final token = _cancelToken = CancelToken();
    try {
      if (!state.embedderInstalled) {
        emit(state.copyWith(phase: EdgeAiPhase.downloadingEmbedder, progress: 0));
        await _ai.installEmbedder(onProgress: _progress, cancelToken: token);
        emit(state.copyWith(embedderInstalled: true));
      }
      if (!state.chatInstalled) {
        emit(state.copyWith(phase: EdgeAiPhase.downloadingChat, progress: 0));
        await _ai.installChatModel(onProgress: _progress, cancelToken: token);
        emit(state.copyWith(chatInstalled: true));
      }
      emit(state.copyWith(phase: EdgeAiPhase.indexing, progress: 0));
      await _knowledge.ensureIndexed(
        onProgress: (done, total) => _progress((done * 100 / total).round()),
      );
      if (isClosed) return;
      emit(state.copyWith(phase: EdgeAiPhase.idle, indexReady: true, progress: 0));
    } catch (e) {
      if (isClosed) return;
      final cancelled = token.isCancelled || CancelToken.isCancel(e);
      if (!cancelled) debugPrint('EdgeAiCubit: setup failed: $e');
      // Retried on the next resume / Wi-Fi change, never in a tight loop.
      emit(state.copyWith(
        phase: EdgeAiPhase.idle,
        progress: 0,
        error: cancelled
            ? null
            : e is DownloadException
            ? 'Download paused. It resumes on Wi-Fi.'
            : 'Offline AI setup failed. Try again later.',
      ));
    } finally {
      if (identical(_cancelToken, token)) _cancelToken = null;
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
