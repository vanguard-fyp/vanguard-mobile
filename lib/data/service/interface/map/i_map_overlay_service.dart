import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';

/// Provides the extra map overlays: disaster-affected areas and AI-recommended
/// evacuation routes.
///
/// [MapOverlayService] talks to the Vanguard API. Failures are thrown, never
/// replaced with sample data, so the map can show the layer as unavailable.
abstract interface class IMapOverlayService {
  Future<List<AffectedArea>> fetchAffectedAreas();

  /// Evacuation routes, optionally tailored to the user's origin.
  Future<List<EvacuationRoute>> fetchEvacuationRoutes({
    double? lat,
    double? lng,
  });

  /// Personal AI plan: the most suitable reachable shelters for this origin,
  /// best first, each with reasons (the first carries the AI recommendation).
  /// Returns an empty list when no reachable destination exists; throws when
  /// the planner itself cannot be reached.
  ///
  /// [need] is what the citizen is looking for: 'shelter' (a safe place to
  /// stay), 'medical' (medical help) or 'medicine' (medicine / first aid).
  Future<List<EvacuationRoute>> planEvacuation({
    required double lat,
    required double lng,
    String need = 'shelter',
  });
}
