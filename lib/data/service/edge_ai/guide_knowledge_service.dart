import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_edge_ai_rag/flutter_edge_ai_rag.dart';
import 'package:flutter_edge_ai_sqlite/flutter_edge_ai_sqlite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/static/first_aid_guide_data.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/data/static/safety_guide_data.dart';

/// Which bundled guide a passage came from, so the UI can link back to it.
enum GuideSourceKind { safety, hazard, firstAid }

class GuideSource {
  const GuideSource({
    required this.kind,
    required this.disasterType,
    required this.section,
    this.hazardIndex,
  });

  final GuideSourceKind kind;

  /// e.g. "Flood" — the [SafetyGuideData] key or the [HazardGuide.label].
  final String disasterType;

  /// e.g. "During", "Do's", "Supplies".
  final String section;

  /// Index into [kHazardGuides] for hazard passages.
  final int? hazardIndex;

  String get label => kind == GuideSourceKind.firstAid
      ? 'First aid · $disasterType'
      : '$disasterType · $section';

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'type': disasterType,
    'section': section,
    'hazardIndex': ?hazardIndex,
  };

  static GuideSource? fromJson(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return GuideSource(
        kind: GuideSourceKind.values.byName(m['kind'] as String),
        disasterType: m['type'] as String,
        section: m['section'] as String,
        hazardIndex: (m['hazardIndex'] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// One retrievable chunk of guide text.
class GuidePassage {
  const GuidePassage({
    required this.id,
    required this.text,
    required this.source,
    this.similarity,
  });

  final String id;
  final String text;
  final GuideSource source;
  final double? similarity;
}

/// Offline semantic search over Vanguard's bundled safety guides
/// ([SafetyGuideData], [kHazardGuides]) and first-aid steps
/// ([kFirstAidTopics]).
///
/// Passages are embedded once with EmbeddingGemma 2 into a sqlite-vec store in
/// the app's documents directory. A hash of the corpus is kept in
/// SharedPreferences so an app update that edits the guides re-indexes them.
class GuideKnowledgeService {
  GuideKnowledgeService._();
  static final GuideKnowledgeService instance = GuideKnowledgeService._();

  /// Names the embedding pipeline: EmbeddingGemma 2 text tower at
  /// [EdgeAiService.embedderRevision] with its retrieval prefixes. Shared by
  /// the 270m/440m/740m bundles (identical text towers).
  static const _profileId = 'embeddinggemma2-litertlm-text-4410a540ce75-prefix-v1';
  static const _dbName = 'guide-embeddinggemma2-text-v1.db';
  static const _hashKey = 'edge_ai.guide_index_hash';

  final _rag = FlutterEdgeAiRag(
    providers: const [SqliteVectorStoreProvider()],
  );
  Future<RagIndex>? _opening;
  Future<void>? _indexing;

  // ── Corpus ────────────────────────────────────────────────────────────────

  /// Every guide section as a passage. Each stays well under the embedder's
  /// 1024-token limit (a section is at most a handful of short steps).
  static List<GuidePassage> buildCorpus() {
    final passages = <GuidePassage>[];

    for (final type in SafetyGuideData.allTypes) {
      final content = SafetyGuideData.get(type)!;
      for (final phase in content.phases) {
        passages.add(
          GuidePassage(
            id: 'safety:$type:${phase.label}',
            text: '$type — ${phase.label} the disaster:\n'
                '${phase.steps.map((s) => '- $s').join('\n')}',
            source: GuideSource(
              kind: GuideSourceKind.safety,
              disasterType: type,
              section: phase.label,
            ),
          ),
        );
      }
    }

    for (final g in kHazardGuides) {
      GuidePassage hazard(String section, String body) => GuidePassage(
        id: 'hazard:${g.index}:$section',
        text: '${g.label} — $section:\n$body',
        source: GuideSource(
          kind: GuideSourceKind.hazard,
          disasterType: g.label,
          section: section,
          hazardIndex: g.index,
        ),
      );
      String bullets(List<String> items) =>
          items.map((s) => '- $s').join('\n');

      passages
        ..add(hazard('Overview', '${g.subtitle}\n${g.quickTip}'))
        ..add(hazard("Do's", bullets(g.dosList)))
        ..add(hazard("Don'ts", bullets(g.dontsList)))
        ..add(hazard('Supplies', bullets(g.supplies)));
    }

    for (final t in kFirstAidTopics) {
      passages.add(
        GuidePassage(
          id: 'firstaid:${t.title}',
          text: 'First aid — ${t.title}:\n'
              '${t.steps.map((s) => '- $s').join('\n')}',
          source: GuideSource(
            kind: GuideSourceKind.firstAid,
            disasterType: t.title,
            section: 'First aid',
          ),
        ),
      );
    }
    return passages;
  }

  /// FNV-1a over the corpus text — changes whenever any guide text changes.
  static String _corpusHash(List<GuidePassage> corpus) {
    var hash = 0x811c9dc5;
    for (final unit in corpus.map((c) => '${c.id}\u0000${c.text}').join('\u0001').codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return '${corpus.length}-${hash.toRadixString(16)}';
  }

  // ── Index lifecycle ───────────────────────────────────────────────────────

  Future<String> _dbPath() async =>
      p.join((await getApplicationDocumentsDirectory()).path, _dbName);

  /// Single-flight open; one live index per location for the whole app.
  Future<RagIndex> _index() => _opening ??= () async {
    try {
      return await _rag.open(
        spec: VectorStoreSpec(
          providerId: SqliteVectorStoreProvider.providerId,
          location: await _dbPath(),
        ),
        embedder: FlutterEdgeAiActiveEmbedder(profileId: _profileId),
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }();

  /// Cheap check (no model load): was the current corpus already indexed?
  Future<bool> isIndexCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_hashKey) == _corpusHash(buildCorpus());
  }

  /// Embeds every passage unless the stored index already matches the
  /// corpus. [onProgress] reports passages done out of the total.
  Future<void> ensureIndexed({
    void Function(int done, int total)? onProgress,
  }) => _indexing ??= () async {
    try {
      final corpus = buildCorpus();
      final hash = _corpusHash(corpus);
      final prefs = await SharedPreferences.getInstance();
      final index = await _index();
      if (prefs.getString(_hashKey) == hash &&
          (await index.stats()).documentCount == corpus.length) {
        return;
      }

      await prefs.remove(_hashKey);
      await index.clear();
      for (var i = 0; i < corpus.length; i++) {
        final c = corpus[i];
        await index.add(
          id: c.id,
          document: EmbeddingInput.text(c.text),
          metadata: jsonEncode(c.source.toJson()),
        );
        onProgress?.call(i + 1, corpus.length);
      }
      await index.flush();
      await prefs.setString(_hashKey, hash);
    } finally {
      _indexing = null;
    }
  }();

  /// Marks the guide index as stale and empties it if it is open. Called when
  /// the offline pack is removed: the vectors belong to the deleted embedder.
  Future<void> forgetIndex() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hashKey);
    if (_opening == null) return;
    try {
      await (await _index()).clear();
    } catch (e) {
      debugPrint('GuideKnowledgeService: could not clear index: $e');
    }
  }

  /// The [topK] passages closest in meaning to [question].
  Future<List<GuidePassage>> search(String question, {int topK = 4}) async {
    await ensureIndexed();
    final index = await _index();
    final hits = await index.search(
      query: EmbeddingInput.text(question),
      topK: topK,
    );
    return [
      for (final h in hits)
        if (GuideSource.fromJson(h.metadata) case final source?)
          GuidePassage(
            id: h.id,
            text: h.content,
            source: source,
            similarity: h.similarity,
          ),
    ];
  }
}
