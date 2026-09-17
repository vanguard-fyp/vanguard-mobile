import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/data/service/interface/incidents/i_insight_service.dart';

/// Offline, deterministic mock for [IInsightService].
///
/// Returns believable AI-style summaries so the incidents UI can be exercised
/// before the Vanguard API implements `/incidents/insights`. Swap this for
/// [InsightService] by setting `APP_DATA_MODE=api`.
class MockInsightService implements IInsightService {
  @override
  Future<IncidentInsight> fetchInsight({
    required String scope,
    double? lat,
    double? lng,
    String? query,
  }) async {
    // Simulate a short generation latency.
    await Future.delayed(const Duration(milliseconds: 700));

    if (scope == 'global') {
      return IncidentInsight(
        scope: 'global',
        riskLevel: 'Moderate',
        summary:
            'Global hazard activity is moderate. Several tropical systems are '
            'active across the Western Pacific, with elevated flood risk in '
            'parts of Southeast Asia. No red-level alerts affect Malaysia '
            'directly at this time.',
        highlights: const [
          '2 orange-level tropical cyclones tracked in the last 24h',
          'Flood alerts concentrated across Indonesia and the Philippines',
          'No active red alerts within 500 km of Malaysia',
        ],
        advice:
            'Stay informed on regional cyclone tracks if you have travel '
            'planned across the Western Pacific.',
        generatedAt: DateTime.now(),
      );
    }

    // Local (Malaysia) scope.
    return IncidentInsight(
      scope: 'local',
      riskLevel: 'High',
      summary:
          'Flooding is the dominant local hazard right now, with the highest '
          'concentration of active reports in Selangor and Johor. Response '
          'teams are mobilised on the most critical incidents nearby.',
      highlights: const [
        '3 active flood incidents within ~50 km',
        '1 critical incident currently being responded to',
        'Landslide risk elevated after continued rainfall',
      ],
      advice:
          'Avoid low-lying roads in your area and keep an emergency kit ready. '
          'Follow the flood safety guide for step-by-step actions.',
      generatedAt: DateTime.now(),
    );
  }
}
