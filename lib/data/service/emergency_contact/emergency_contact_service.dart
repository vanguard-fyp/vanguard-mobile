import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_emergency_contact_service.dart';

/// On-device store for the user's personal emergency contacts.
///
/// Emergency contacts are private to the user and are intentionally kept on the
/// device only (SharedPreferences) — they are never uploaded to Supabase. This
/// replaces the previous Supabase-backed implementation.
class EmergencyContactService implements IEmergencyContactService {
  static const _key = 'emergency_contacts_v1';

  Future<List<EmergencyContact>> _read(SharedPreferences prefs) async {
    final raw = prefs.getStringList(_key) ?? const [];
    return raw
        .map((s) {
          try {
            return EmergencyContact.fromSupabase(
              Map<String, dynamic>.from(jsonDecode(s) as Map),
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<EmergencyContact>()
        .toList();
  }

  Future<void> _write(
    SharedPreferences prefs,
    List<EmergencyContact> contacts,
  ) async {
    final encoded = contacts
        .map((c) => jsonEncode({'id': c.id, ...c.toJson()}))
        .toList();
    await prefs.setStringList(_key, encoded);
  }

  @override
  Future<List<EmergencyContact>> loadContacts() async {
    final prefs = await SharedPreferences.getInstance();
    return _read(prefs);
  }

  @override
  Future<void> addContact(EmergencyContact contact) async {
    final prefs = await SharedPreferences.getInstance();
    final contacts = await _read(prefs);
    final withId = contact.id.isEmpty
        ? EmergencyContact(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: contact.name,
            phoneNumber: contact.phoneNumber,
            relationship: contact.relationship,
            avatarUrl: contact.avatarUrl,
          )
        : contact;
    // Avoid duplicates (same name + phone).
    final exists = contacts.any(
      (c) => c.name == withId.name && c.phoneNumber == withId.phoneNumber,
    );
    if (!exists) {
      contacts.add(withId);
      await _write(prefs, contacts);
    }
  }

  @override
  Future<void> updateContact(EmergencyContact contact) async {
    final prefs = await SharedPreferences.getInstance();
    final contacts = await _read(prefs);
    final index = contacts.indexWhere((c) => c.id == contact.id);
    if (index != -1) {
      contacts[index] = contact;
      await _write(prefs, contacts);
    }
  }

  @override
  Future<void> deleteContact(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final contacts = await _read(prefs)
      ..removeWhere((c) => c.id == id);
    await _write(prefs, contacts);
  }
}
