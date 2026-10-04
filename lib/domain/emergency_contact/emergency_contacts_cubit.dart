import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/service/interface/emergency_contact/i_emergency_contact_service.dart';

class EmergencyContactsState {
  const EmergencyContactsState({
    this.contacts = const [],
    this.isLoading = false,
    this.error,
  });

  final List<EmergencyContact> contacts;
  final bool isLoading;
  final String? error;

  EmergencyContactsState copyWith({
    List<EmergencyContact>? contacts,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) => EmergencyContactsState(
    contacts: contacts ?? this.contacts,
    isLoading: isLoading ?? this.isLoading,
    error: clearError ? null : error ?? this.error,
  );
}

class EmergencyContactsCubit extends Cubit<EmergencyContactsState> {
  EmergencyContactsCubit(this._service) : super(const EmergencyContactsState());

  final IEmergencyContactService _service;

  Future<void> loadContacts() async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      emit(EmergencyContactsState(contacts: await _service.loadContacts()));
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: error.toString()));
    }
  }

  Future<void> addContact(EmergencyContact contact) async {
    await _service.addContact(contact);
    await loadContacts();
  }

  Future<void> updateContact(EmergencyContact contact) async {
    await _service.updateContact(contact);
    await loadContacts();
  }

  Future<void> deleteContact(String id) async {
    await _service.deleteContact(id);
    await loadContacts();
  }
}
