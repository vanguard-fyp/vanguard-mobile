import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';

/// Provides AI-generated situational insights for the incidents feature.
///
/// Two implementations exist: [InsightService] (real backend over HTTP) and
/// `MockInsightService` (deterministic offline data). The active one is chosen
/// by [AppDataMode] in `main.dart`, mirroring the matching-service seam.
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
