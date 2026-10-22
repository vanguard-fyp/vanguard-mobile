import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/data/service/user/medical_info_store.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/qr_bottom_sheet.dart';

/// Everything the Emergency ID sheet needs, gathered once.
class EmergencyIdData {
  const EmergencyIdData({
    required this.user,
    required this.name,
    required this.medical,
    required this.contacts,
  });

  final AppUser user;
  final String name;
  final MedicalInfo medical;
  final List<EmergencyContact> contacts;

  String? get phone =>
      (user.phone?.trim().isEmpty ?? true) ? null : user.phone!.trim();

  /// Standard vCard 3.0 that any phone camera offers to save as a contact.
  ///
  /// [emergency] adds the medical summary to NOTE and the emergency contacts
  /// as extra labelled numbers ("ICE · Mum"), so a responder can call them
  /// straight from the saved contact.
  String vCard({required bool emergency}) {
    // Escape values first, then join note lines with a vCard line break.
    String esc(String v) => v
        .replaceAll('\\', '\\\\')
        .replaceAll(',', '\\,')
        .replaceAll(';', '\\;')
        .replaceAll('\n', '\\n');

    final lines = <String>[
      'BEGIN:VCARD',
      'VERSION:3.0',
      'FN:${esc(name)}',
      'N:${esc(name)};;;;',
      if (phone != null) 'TEL;TYPE=CELL:${esc(phone!)}',
      if (user.email.isNotEmpty) 'EMAIL:${esc(user.email)}',
    ];

    if (emergency) {
      var i = 1;
      for (final c in contacts.take(3)) {
        final label = [
          'ICE',
          c.name.trim(),
          if (c.relationship.trim().isNotEmpty) '(${c.relationship.trim()})',
        ].join(' ');
        lines
          ..add('item$i.TEL:${esc(c.phoneNumber.trim())}')
          ..add('item$i.X-ABLabel:${esc(label)}');
        i++;
      }

      final note = <String>[
        'EMERGENCY INFO (Vanguard)',
        if (medical.bloodType.isNotEmpty) 'Blood type: ${medical.bloodType}',
        if (medical.allergies.isNotEmpty) 'Allergies: ${medical.allergies}',
        if (medical.conditions.isNotEmpty) 'Conditions: ${medical.conditions}',
        if (medical.medications.isNotEmpty)
          'Medications: ${medical.medications}',
        if (medical.emergencyNote.isNotEmpty) 'Note: ${medical.emergencyNote}',
        for (final c in contacts.take(3))
          'In an emergency call ${c.name.trim()}'
              '${c.relationship.trim().isEmpty ? '' : ' (${c.relationship.trim()})'}'
              ': ${c.phoneNumber.trim()}',
      ];
      lines.add('NOTE:${note.map(esc).join('\\n')}');
    }

    lines.add('END:VCARD');
    return lines.join('\r\n');
  }
}

/// Opens the Emergency ID sheet for [user].
Future<void> showProfileQR(BuildContext context, AppUser user) async {
  final medical = await MedicalInfoStore.load();
  if (!context.mounted) return;

  List<EmergencyContact> contacts = const [];
  try {
    contacts = context.read<EmergencyContactsCubit>().state.contacts;
  } catch (_) {}

  final data = EmergencyIdData(
    user: user,
    name: medical.fullName.isNotEmpty
        ? medical.fullName
        : user.displayNameOrEmail,
    medical: medical,
    contacts: contacts,
  );

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => QRBottomSheet(data: data),
  );
}
