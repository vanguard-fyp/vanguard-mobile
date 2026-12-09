import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which emergency-kit items the user has packed, per hazard.
///
/// Local only (SharedPreferences): no network, works offline. Items are
/// stored by their text, so reordering a guide's list keeps the ticks.
class KitChecklistStore {
  KitChecklistStore._();

  static String _key(String hazard) =>
      'kit_checklist_v1_${hazard.toLowerCase().replaceAll(' ', '_')}';

  static Future<Set<String>> load(String hazard) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key(hazard)) ?? const <String>[]).toSet();
  }

  static Future<void> save(String hazard, Set<String> packed) async {
    final prefs = await SharedPreferences.getInstance();
    if (packed.isEmpty) {
      await prefs.remove(_key(hazard));
    } else {
      await prefs.setStringList(_key(hazard), packed.toList());
    }
  }
}
