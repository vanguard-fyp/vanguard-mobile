import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';

/// In-memory development data.  It is intentionally isolated from widgets so
/// it can later be replaced by an API-backed implementation without a UI
/// migration.
class MockEmergencyContactService {
  MockEmergencyContactService()
      : _contacts = [
          EmergencyContact(
            id: 'mock-contact-1',
            name: 'Emergency Services',
            relationship: 'Emergency',
            phoneNumber: '999',
          ),
          EmergencyContact(
            id: 'mock-contact-2',
            name: 'Alex Tan',
            relationship: 'Family',
            phoneNumber: '+60123456789',
          ),
        ];

  final List<EmergencyContact> _contacts;

  Future<List<EmergencyContact>> loadContacts() async => List.of(_contacts);

  Future<void> addContact(EmergencyContact contact) async {
    _contacts.add(contact);
  }

  Future<void> updateContact(EmergencyContact contact) async {
    final index = _contacts.indexWhere((item) => item.id == contact.id);
    if (index == -1) throw StateError('Contact not found');
    _contacts[index] = contact;
  }

  Future<void> deleteContact(String id) async {
    _contacts.removeWhere((item) => item.id == id);
  }
}
