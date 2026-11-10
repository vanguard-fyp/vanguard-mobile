import 'package:latlong2/latlong.dart';

/// Malaysia sits on two landmasses with no road between them: the peninsula
/// (with Singapore and southern Thailand) and Borneo (Sabah, Sarawak,
/// Labuan, Brunei, Kalimantan). Driving directions can never cross from one
/// to the other, so the map must not draw a line across the South China Sea.
enum Landmass { peninsula, borneo, other }

/// Rough bounding regions, generous enough for every Malaysian address.
/// The South China Sea gap between them (about 105°E–109°E) is wide, so a
/// simple longitude split is reliable.
Landmass landmassOf(LatLng p) {
  final lat = p.latitude, lng = p.longitude;
  if (lat >= 0.8 && lat <= 7.6 && lng >= 108.5 && lng <= 119.5) {
    return Landmass.borneo;
  }
  if (lat >= 1.0 && lat <= 8.0 && lng >= 99.0 && lng <= 105.0) {
    return Landmass.peninsula;
  }
  return Landmass.other;
}

/// True when [a] and [b] are on different known landmasses, so no road
/// route can join them.
bool separatedBySea(LatLng a, LatLng b) {
  final la = landmassOf(a), lb = landmassOf(b);
  return la != Landmass.other && lb != Landmass.other && la != lb;
}

/// Human name for a landmass, for messages.
String landmassName(Landmass m) => switch (m) {
  Landmass.peninsula => 'Peninsular Malaysia',
  Landmass.borneo => 'Sabah / Sarawak',
  Landmass.other => 'there',
};
