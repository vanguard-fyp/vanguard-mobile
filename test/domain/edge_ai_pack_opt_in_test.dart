import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/guide_knowledge_service.dart';
import 'package:vanguard_mobile/domain/edge_ai/edge_ai_cubit.dart';

/// The offline AI pack (~2.8 GB) is opt-in: nothing downloads until the user
/// asks, only on Wi-Fi, and cancel / remove leave nothing behind.

class FakeAi implements EdgeAiService {
  bool chat = false;
  bool embedder = false;
  int installs = 0;
  int uninstalls = 0;
  int cleanups = 0;
  Completer<void>? chatDownload; // set to hold the chat download open

  @override
  Future<EdgeAiSupport> checkSupport() async =>
      const EdgeAiSupport(supported: true, ramMb: 8000);

  @override
  Future<bool> isChatModelInstalled() async => chat;

  @override
  bool isEmbedderInstalled() => embedder;

  @override
  Future<void> installEmbedder({
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    installs++;
    embedder = true;
  }

  @override
  Future<void> installChatModel({
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    installs++;
    final hold = chatDownload;
    if (hold != null) {
      cancelToken?.whenCancelled.then((_) {
        if (!hold.isCompleted) {
          hold.completeError(
            DownloadCancelledException('cancelled', StackTrace.current),
          );
        }
      });
      await hold.future;
    }
    chat = true;
  }

  @override
  Future<void> uninstallAll() async {
    uninstalls++;
    chat = embedder = false;
  }

  @override
  Future<int> cleanupPartialDownloads() async {
    cleanups++;
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeKnowledge implements GuideKnowledgeService {
  bool indexed = false;
  int forgets = 0;

  @override
  Future<bool> isIndexCurrent() async => indexed;

  @override
  Future<void> ensureIndexed({void Function(int, int)? onProgress}) async {
    indexed = true;
  }

  @override
  Future<void> forgetIndex() async {
    forgets++;
    indexed = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeConnectivity implements Connectivity {
  FakeConnectivity(this.result);
  List<ConnectivityResult> result;
  final controller = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => result;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      controller.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MemoryPreference implements OfflineAiPreference {
  MemoryPreference([this.value]);
  bool? value;

  @override
  Future<bool?> load() async => value;

  @override
  Future<void> save(bool optedIn) async => value = optedIn;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAi ai;
  late FakeKnowledge knowledge;
  late FakeConnectivity net;
  late MemoryPreference pref;

  EdgeAiCubit build() => EdgeAiCubit(
    ai,
    knowledge,
    connectivity: net,
    preference: pref,
  );

  setUp(() {
    ai = FakeAi();
    knowledge = FakeKnowledge();
    net = FakeConnectivity([ConnectivityResult.wifi]);
    pref = MemoryPreference();
  });

  test('a fresh install downloads nothing until the user opts in', () async {
    final cubit = build();
    await cubit.refresh();
    expect(ai.installs, 0);
    expect(cubit.state.optedIn, isFalse);
    expect(cubit.state.isReady, isFalse);
    expect(ai.cleanups, 1, reason: 'leftovers of old downloads are removed');
    await cubit.close();
  });

  test('download installs the pack and remembers the choice', () async {
    final cubit = build();
    await cubit.refresh();
    await cubit.download();
    expect(cubit.state.isReady, isTrue);
    expect(pref.value, isTrue);
    await cubit.close();
  });

  test('on mobile data the download waits for Wi-Fi', () async {
    net.result = [ConnectivityResult.mobile];
    final cubit = build();
    await cubit.refresh();
    await cubit.download();
    expect(ai.installs, 0);
    expect(cubit.state.waitingForWifi, isTrue);

    net.result = [ConnectivityResult.wifi];
    net.controller.add(net.result);
    await pumpEventQueue();
    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.waitingForWifi, isFalse);
    await cubit.close();
  });

  test('cancel stops the download and deletes what was fetched', () async {
    ai.chatDownload = Completer<void>();
    final cubit = build();
    await cubit.refresh();
    unawaited(cubit.download());
    await pumpEventQueue();
    expect(cubit.state.phase, EdgeAiPhase.downloadingChat);

    await cubit.cancel();
    expect(cubit.state.phase, EdgeAiPhase.idle);
    expect(cubit.state.optedIn, isFalse);
    expect(cubit.state.hasAnyInstalled, isFalse);
    expect(cubit.state.error, isNull, reason: 'cancelling is not an error');
    expect(ai.uninstalls, 1);
    expect(pref.value, isFalse);
    await cubit.close();
  });

  test('remove deletes the installed pack and the guide index', () async {
    pref.value = true;
    ai
      ..chat = true
      ..embedder = true;
    knowledge.indexed = true;
    final cubit = build();
    await cubit.refresh();
    expect(cubit.state.isReady, isTrue);

    await cubit.remove();
    expect(cubit.state.hasAnyInstalled, isFalse);
    expect(cubit.state.isReady, isFalse);
    expect(knowledge.forgets, 1);
    expect(pref.value, isFalse);
    await cubit.close();
  });

  test('phones that already had the pack stay opted in', () async {
    ai
      ..chat = true
      ..embedder = true;
    final cubit = build();
    await cubit.refresh();
    expect(cubit.state.optedIn, isTrue);
    expect(pref.value, isTrue);
    expect(ai.cleanups, 0);
    await cubit.close();
  });
}
