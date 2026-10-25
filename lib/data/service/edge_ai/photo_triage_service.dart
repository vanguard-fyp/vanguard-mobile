import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:vanguard_mobile/core/utils/ai_markdown.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';


class PhotoTriage {
  const PhotoTriage({
    required this.isHazard,
    this.type,
    this.severity,
    this.description = '',
  });

  final bool isHazard;

  final String? type;

  final String? severity;

  final String description;
}
class PhotoTriageService {
  PhotoTriageService({EdgeAiService? ai})
    : _ai = ai ?? EdgeAiService.instance;

  final EdgeAiService _ai;

  static const types = [
    'Flood',
    'Flash Flood',
    'Landslide',
    'Severe Storm',
    'Forest Fire',
    'Haze',
    'Earthquake',
    'Drought',
  ];
  static const severities = ['Low', 'Medium', 'High', 'Critical'];

  // Description first, then the label: a small model classifies far better
  // after it has put what it sees into words. No yes/no "is it a hazard"
  // question — that made it answer "no" for real flood photos; the person is
  // reporting a hazard and confirms the suggestion anyway.
  static final _prompt =
      'Someone in Malaysia took this photo to report a disaster or hazard '
      'in a reporting app. Look closely at the photo.\n'
      'Reply with ONLY this JSON object, no other text:\n'
      '{"description": "what you can see, in English, 1-2 factual sentences, '
      'at most 35 words (for example floodwater and how deep, mud or fallen '
      'earth, smoke or fire, fallen trees, damaged buildings, people at '
      'risk)", '
      '"type": the best match from ${jsonEncode(types)}, or null only if '
      'nothing like these is visible, '
      '"severity": one of ${jsonEncode(severities)}, or null if unsure}\n'
      'Describe only what you can see; do not guess places or numbers.';

  Future<PhotoTriage> analyse(Uint8List imageBytes) async {
    final reply = await _ai.askAboutImage(imageBytes, prompt: _prompt);
    debugPrint('PhotoTriageService reply: $reply');
    return parse(reply);
  }

  /// Backup when the model describes a hazard but leaves "type" empty.
  static String? typeFromDescription(String description) {
    final s = description.toLowerCase();
    bool has(String pattern) => RegExp(pattern).hasMatch(s);
    if (has(r'flash flood|fast[- ]flowing|rushing water|torrent')) {
      return 'Flash Flood';
    }
    if (has(r'flood|submerged|waterlogged|inundat|water (on|covering|level)|'
        r'knee[- ]deep|waist[- ]deep|banjir')) {
      return 'Flood';
    }
    if (has(r'landslide|mudslide|collapsed slope|fallen earth|soil|debris '
        r'flow|mud|rockfall|tanah runtuh')) {
      return 'Landslide';
    }
    if (has(r'haze|hazy|smog|poor visibility|jerebu')) return 'Haze';
    if (has(r'fire|flame|burning|smoke|kebakaran')) return 'Forest Fire';
    if (has(r'storm|fallen tree|uprooted|strong wind|lightning|roof (blown|'
        r'torn)|ribut')) {
      return 'Severe Storm';
    }
    if (has(r'earthquake|crack(ed)? (road|wall|ground)|gempa')) {
      return 'Earthquake';
    }
    if (has(r'drought|dried|dry (river|riverbed|land)|cracked earth|kemarau')) {
      return 'Drought';
    }
    return null;
  }

  /// Reads the model's JSON, tolerating code fences or stray text around it,
  /// and keeps only values the form accepts.
  static PhotoTriage parse(String reply) {
    final start = reply.indexOf('{');
    final end = reply.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const FormatException('No JSON in the model reply');
    }
    final m = jsonDecode(reply.substring(start, end + 1)) as Map<String, dynamic>;
    String? oneOf(Object? v, List<String> allowed) {
      final s = v?.toString().trim().toLowerCase();
      for (final a in allowed) {
        if (a.toLowerCase() == s) return a;
      }
      return null;
    }

    // Goes into the report's plain text field: no Markdown markers.
    final description = AiMarkdown.plain(m['description']?.toString() ?? '');
    final type = oneOf(m['type'], types) ?? typeFromDescription(description);
    return PhotoTriage(
      isHazard: type != null,
      type: type,
      severity: oneOf(m['severity'], severities),
      description: description.length > 500
          ? description.substring(0, 500)
          : description,
    );
  }
}
