/// An AI-generated insight/summary describing the current incident landscape
/// for a given scope (local or global).
///
/// The backend is expected to return a short natural-language [summary] plus a
/// small set of [highlights] (bullet points) and an optional [advice] string
/// with a suggested action. The model tolerates partial payloads so the UI can
/// degrade gracefully while the backend evolves.
class IncidentInsight {
  const IncidentInsight({
    required this.scope,
    required this.summary,
    this.highlights = const [],
    this.advice,
    this.riskLevel,
    this.generatedAt,
  });

  /// 'local' | 'global'.
  final String scope;

  /// Short natural-language summary of the current situation.
  final String summary;

  /// Bullet-point takeaways (e.g. "3 active floods in Selangor").
  final List<String> highlights;

  /// Optional single recommended action for the user.
  final String? advice;

  /// Optional overall risk read: 'Low' | 'Moderate' | 'High' | 'Severe'.
  final String? riskLevel;

  final DateTime? generatedAt;

  factory IncidentInsight.fromJson(Map<String, dynamic> json) {
    return IncidentInsight(
      scope: (json['scope'] ?? 'local').toString(),
      summary: (json['summary'] ?? '').toString(),
      highlights: _toStringList(json['highlights']),
      advice: json['advice'] as String?,
      riskLevel: json['risk_level'] as String? ?? json['riskLevel'] as String?,
      generatedAt: _toDateTime(json['generated_at'] ?? json['generatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
    'scope': scope,
    'summary': summary,
    'highlights': highlights,
    'advice': advice,
    'risk_level': riskLevel,
    'generated_at': generatedAt?.toIso8601String(),
  };

  static List<String> _toStringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    return const [];
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }
}
