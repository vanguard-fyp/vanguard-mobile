import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';

/// Provides AI-generated situational insights for the incidents feature.
///
/// Implemented by [InsightService] (real backend over HTTP).
abstract interface class IInsightService {
  /// Returns an AI summary for the given [scope] ('local' | 'global').
  ///
  /// Optional [lat]/[lng] let the backend tailor a local summary to the user's
  /// position; [query] narrows the summary to a search term when present.
  Future<IncidentInsight> fetchInsight({
    required String scope,
    double? lat,
    double? lng,
    String? query,
  });
}
