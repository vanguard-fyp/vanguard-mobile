import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/guide_knowledge_service.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/facility_cache.dart';
import 'package:vanguard_mobile/data/static/first_aid_guide_data.dart';

class OfflinePlan {
  const OfflinePlan({
    required this.prompt,
    required this.passages,
    required this.places,
    this.placesNote,
    this.placesOnly = false,
  });

  final String prompt;

  /// The caller only asked where / which number: answer with [placesNote]
  /// alone — no model call, so no padding and no invented advice.
  final bool placesOnly;

  /// Guide / first-aid passages the reply is grounded on.
  final List<GuidePassage> passages;

  /// Nearest relevant facilities (from the saved snapshot) for place cards.
  final List<AICallPlace> places;

  /// Verified nearby-place facts written by the app, not the model —
  /// appended to the reply when the caller asked about places or numbers.
  final String? placesNote;
}

/// AI Assist's brain when the Vanguard server cannot be reached. Runs fully
/// on the phone:
///  * Gemma answers from the closest bundled guide and first-aid passages
///    (RAG), in English;
///  * nearby shelters / hospitals / police / Bomba come from the facility
///    list saved the last time the phone was online, measured from the GPS
///    fix (GPS needs no internet) or the last seen location. The APP writes
///    those facts; the model is told never to name places, because a small
///    model invents plausible ones.
class OfflineAssistantService {
  OfflineAssistantService({
    EdgeAiService? ai,
    GuideKnowledgeService? knowledge,
  }) : _ai = ai ?? EdgeAiService.instance,
       _knowledge = knowledge ?? GuideKnowledgeService.instance;

  final EdgeAiService _ai;
  final GuideKnowledgeService _knowledge;

  /// Prior turns sent with the question, so "what next?" has context.
  static const _historyTurns = 4;

  /// Beyond this, the saved list is from another area: "nearest" would lie.
  static const _maxUsefulKm = 30.0;

  static const _system =
      'You are Vanguard AI, an emergency assistant for people in Malaysia, '
      'running offline on their phone with no internet. Always reply in '
      'English, even when the caller writes or speaks in Malay. '
      "Answer exactly what the caller asked, for their situation. The "
      'numbered passages are reference material: use only the parts that '
      'answer the question, ignore passages that do not, and never quote or '
      'summarise a passage for its own sake. If none fit, use widely '
      'accepted basic first-aid or safety advice. '
      'Be brief: give only the 2 or 3 most important actions for the '
      "caller's situation, one short sentence each, most urgent first. Do not "
      'repeat the whole passage, add an introduction, a summary or a '
      'disclaimer. Your reply is read aloud: at most 45 words, no markdown. '
      'Mention 999 only if the situation is life-threatening, and only once. '
      'NEVER name any specific shelter, hospital, clinic, police station, '
      'fire station, building, street or address, and never give any other '
      'phone number: the app adds verified nearby places after your reply.';

  /// Gathers the passages and nearby places for [question] and builds the
  /// prompt. [lat]/[lng] is the caller's GPS position; null when location is
  /// off or no fix — then the saved list's own location is used, and said so.
  Future<OfflinePlan> prepare(
    String question, {
    List<AIChatMessage> history = const [],
    double? lat,
    double? lng,
  }) async {
    // Places come from the caller's own words, not the earlier conversation.
    final categories = _categoriesFor(question);
    final asksForPlaces = categories.isNotEmpty;

    if (asksForPlaces && _isPlaceOnly(question)) {
      final (places, note) = await _nearby(categories, lat, lng);
      return OfflinePlan(
        prompt: '',
        passages: const [],
        places: places,
        placesNote: note,
        placesOnly: true,
      );
    }

    final previous = history.lastWhere(
      (m) => m.role == 'user',
      orElse: () => AIChatMessage(role: 'user', content: ''),
    );
    // A short follow-up ("what next?") is searched with the previous message.
    final query = question.split(RegExp(r'\s+')).length < 6
        ? '${previous.content} $question'.trim()
        : question;
    // Three passages keep the model on the point instead of summarising more.
    final passages = await _knowledge.search(query, topK: 3);

    final prompt = StringBuffer()
      ..writeln('Emergency numbers (Malaysia):')
      ..writeAll(
        [for (final n in kEmergencyNumbers) '- ${n.service}: ${n.number}\n'],
      )
      ..writeln()
      ..writeln('Reference passages (use only what is relevant):');
    for (var i = 0; i < passages.length; i++) {
      prompt.writeln('[${i + 1}] ${passages[i].text}\n');
    }
    final recent = history.length > _historyTurns
        ? history.sublist(history.length - _historyTurns)
        : history;
    if (recent.isNotEmpty) {
      prompt.writeln('Conversation so far:');
      for (final m in recent) {
        prompt.writeln(
          '${m.role == 'user' ? 'Caller' : 'Vanguard AI'}: ${m.content}',
        );
      }
      prompt.writeln();
    }
    if (asksForPlaces) {
      prompt.writeln(
        'Note: the app answers the place / phone-number part of this '
        'question itself. Only give the actions the caller should take.\n',
      );
    }
    prompt.write('Caller: $question');

    if (!asksForPlaces) {
      return OfflinePlan(
        prompt: prompt.toString(),
        passages: passages,
        places: const [],
      );
    }
    final (places, note) = await _nearby(categories, lat, lng);
    return OfflinePlan(
      prompt: prompt.toString(),
      passages: passages,
      places: places,
      placesNote: note,
    );
  }


  static bool _isPlaceOnly(String question) {
    final s = question.toLowerCase();
    final asksWhatToDo = RegExp(
      r'\b(how to|how do|how can|how should|what should|what do i do|'
      r'what to do|should i|bleed\w*|bitten|bite|burn\w*|cpr|injur\w*|'
      r'hurt\w*|trapped|stuck|unconscious|breath\w*|'
      r'bagaimana|macam mana|apa perlu|apa patut|apa nak buat|cedera|'
      r'berdarah|terperangkap|pengsan)\b',
    ).hasMatch(s);
    return !asksWhatToDo;
  }

  /// Streams Gemma's reply token by token (without [OfflinePlan.placesNote]).
  Stream<String> reply(OfflinePlan plan) => _ai.generate(
    prompt: plan.prompt,
    systemInstruction: _system,
    // Hard stop well past 45 words, in case the model runs on.
    maxOutputTokens: 110,
  );

  Future<void> stop() => _ai.stop();

  // ── Nearby places (facts from saved data, never from the model) ──────────

  Future<(List<AICallPlace>, String)> _nearby(
    Set<String> categories,
    double? lat,
    double? lng,
  ) async {
    const callForHelp = 'Call 999, or 994 for Bomba.';
    final snapshot = await FacilityCache.load();
    if (snapshot == null || snapshot.facilities.isEmpty) {
      return (
        const <AICallPlace>[],
        'No nearby places are saved on this phone for offline use. '
            '$callForHelp',
      );
    }

    final hasFix = lat != null && lng != null;
    final nearest = snapshot.nearest(
      hasFix ? lat : snapshot.lat,
      hasFix ? lng : snapshot.lng,
    );
    final picks = [
      for (final c in categories) ?_pick(nearest, c),
    ]..sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    final useful = picks
        .where((f) => f.distanceKm! <= _maxUsefulKm)
        .take(3)
        .toList();

    if (useful.isEmpty) {
      return (
        const <AICallPlace>[],
        hasFix
            ? 'The places saved offline are from another area. $callForHelp'
            : 'No saved place of that kind. $callForHelp',
      );
    }

    // Key facts only. Caveats appear only when they change what to trust:
    // no GPS (last seen location) or a list older than a day.
    final stale = DateTime.now().difference(snapshot.savedAt).inHours >= 24;
    final caveat = [
      if (!hasFix) 'from your last seen location',
      if (stale) 'list saved ${_ago(snapshot.savedAt)}',
    ];
    final lines = [
      for (final f in useful)
        'Nearest ${_singular(f.category)}: ${f.name}, '
            '${f.distanceKm!.toStringAsFixed(1)} km'
            '${f.phoneNumber.trim().isEmpty ? '' : ', ${f.phoneNumber.trim()}'}.',
    ];
    if (caveat.isNotEmpty) lines.add('(${caveat.join('; ')})');
    final places = [
      for (final f in useful)
        AICallPlace(
          name: f.name,
          lat: f.lat!,
          lng: f.lng!,
          category: f.category,
          address: f.place,
          phone: f.phoneNumber.trim().isEmpty ? null : f.phoneNumber.trim(),
          distanceKm: f.distanceKm,
        ),
    ];
    return (places, lines.join('\n'));
  }

  static String _singular(String category) => switch (category) {
    'Fire & Rescue' => 'fire station',
    'Police' => 'police station',
    _ => category.toLowerCase(),
  };

  /// The nearest facility of [category]; one with a phone number wins when
  /// it is at most 3 km further away, since a number is what callers need.
  static NearbyContact? _pick(List<NearbyContact> nearest, String category) {
    final ofCategory = nearest
        .where((f) => f.category.toLowerCase() == category.toLowerCase())
        .toList();
    if (ofCategory.isEmpty) return null;
    final closest = ofCategory.first;
    final withPhone = ofCategory
        .where((f) => f.phoneNumber.trim().isNotEmpty)
        .firstOrNull;
    if (withPhone != null &&
        withPhone.distanceKm! - closest.distanceKm! <= 3) {
      return withPhone;
    }
    return closest;
  }

  /// Facility categories the caller asked about (English and Malay).
  static Set<String> _categoriesFor(String text) {
    final s = text.toLowerCase();
    bool has(String pattern) => RegExp(pattern).hasMatch(s);
    final asksForPlace = has(
      r'\b(near\w*|closest|where|location|address|go to|get to|'
      r'number|phone|call|contact|'
      r'terdekat|berdekatan|mana|alamat|nombor|telefon|hubungi)\b',
    );
    final categories = <String>{
      if (has(r'shelter|evacuation cent|relief cent|\bpps\b|pusat pemindahan|'
          r'tempat selamat|tempat pemindahan|balai raya|dewan'))
        'Shelter',
      if (has(r'hospital|clinic|klinik|doctor|doktor|ambulan')) ...[
        'Hospital',
        'Clinic',
      ],
      if (has(r'police|polis')) 'Police',
      if (has(r'fire station|bomba|fire and rescue|fire & rescue'))
        'Fire & Rescue',
      if (has(r'pharmac|farmasi')) 'Pharmacy',
    };
    if (categories.isNotEmpty) return categories;
    // "Where can I go / who can I call?" without naming a facility.
    if (asksForPlace &&
        has(r'help|safe|evacuat|flood|banjir|emergency|kecemasan|selamat')) {
      return {'Shelter', 'Hospital', 'Police'};
    }
    return const {};
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 48) return '${d.inHours} h ago';
    return '${d.inDays} days ago';
  }
}
