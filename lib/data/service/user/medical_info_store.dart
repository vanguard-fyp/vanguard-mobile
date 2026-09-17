import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/data/model/user/medical_info.dart';

/// On-device persistence for the user's [MedicalInfo], via SharedPreferences.
///
/// Kept local and simple: no network, no cubit. Pages read [load] and persist
/// with [save].
class MedicalInfoStore {
  MedicalInfoStore._();

  static const _key = 'medical_info_v1';

  static Future<MedicalInfo> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const MedicalInfo();
    try {
      return MedicalInfo.decode(raw);
    } catch (_) {
      return const MedicalInfo();
    }
  }

  static Future<void> save(MedicalInfo info) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, info.encode());
  }
}
