import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';

/// Provides the extra map overlays: disaster-affected areas and AI-recommended
/// evacuation routes.
///
/// [MapOverlayService] talks to the Vanguard API; `MockMapOverlayService`
/// returns deterministic offline data. Chosen by [AppDataMode] in `main.dart`.
abstract interface class IMapOverlayService {
  Future<List<AffectedArea>> fetchAffectedAreas();

  /// Evacuation routes, optionally tailored to the user's origin.
  Future<List<EvacuationRoute>> fetchEvacuationRoutes({double? lat, double? lng});
}
