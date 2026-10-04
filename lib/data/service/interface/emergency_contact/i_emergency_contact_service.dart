import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';

/// CRUD source for a citizen's personal emergency contacts.
///
/// [EmergencyContactService] persists rows in Supabase (owner-scoped by
/// `user_id`). Implemented directly against Supabase; there is no mock in the
/// live app.
abstract interface class IEmergencyContactService {
  Future<List<EmergencyContact>> loadContacts();
  Future<void> addContact(EmergencyContact contact);
  Future<void> updateContact(EmergencyContact contact);
  Future<void> deleteContact(String id);
}
