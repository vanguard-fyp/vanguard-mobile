import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';

class EmergencyContactService {
  final _supabase = Supabase.instance.client;

  Future<List<EmergencyContact>> loadContacts() async {
    try {
      final response = await _supabase
          .from('emergency_contacts')
          .select()
          .eq('user_id', _supabase.auth.currentUser!.id)
          .order('created_at', ascending: false);

      final contacts = (response as List)
          .map((json) => EmergencyContact.fromSupabase(json))
          .toList();

      return contacts;
    } catch (e) {
      throw Exception('Failed to load contacts: $e');
    }
  }

  Future<void> addContact(EmergencyContact contact) async {
    try {
      await _supabase.from('emergency_contacts').insert({
        ...contact.toJson(),
        'user_id': _supabase.auth.currentUser!.id,
      });
    } catch (e) {
      throw Exception('Failed to add contact: $e');
    }
  }

  Future<void> updateContact(EmergencyContact contact) async {
    try {
      await _supabase
          .from('emergency_contacts')
          .update(contact.toJson())
          .eq('id', contact.id);
    } catch (e) {
      throw Exception('Failed to update contact: $e');
    }
  }

  Future<void> deleteContact(String id) async {
    try {
      await _supabase.from('emergency_contacts').delete().eq('id', id);
    } catch (e) {
      throw Exception('Failed to delete contact: $e');
    }
  }
}
