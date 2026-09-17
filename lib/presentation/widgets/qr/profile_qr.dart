import 'package:flutter/material.dart';

import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/data/service/user/medical_info_store.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/qr_bottom_sheet.dart';

/// Builds the emergency identity QR and opens the profile QR sheet.
///
/// The QR encodes a standard **vCard** so any phone camera / QR scanner
/// recognises it as a contact — offering to save the name, phone and email —
/// and shows the critical emergency details (blood type, allergies, conditions,
/// medications, note) in the readable NOTE field. This is far more useful to a
/// first responder than an opaque JSON blob.
Future<void> showProfileQR(BuildContext context, AppUser user) async {
  final medical = await MedicalInfoStore.load();
  if (!context.mounted) return;

  final name = medical.fullName.isNotEmpty
      ? medical.fullName
      : user.displayNameOrEmail;

  final repaintKey = GlobalKey();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (_) {
      return QRBottomSheet(
        user: user,
        repaintKey: repaintKey,
        qrData: _buildVCard(name, user, medical),
        hasMedical: !medical.isEmpty,
        bloodType: medical.bloodType,
      );
    },
  );
}

/// Builds a vCard 3.0 string. The emergency/medical details go into NOTE so
/// they stay visible in any contact/QR reader.
String _buildVCard(String name, AppUser user, MedicalInfo medical) {
  final noteParts = <String>[
    if (medical.bloodType.isNotEmpty) 'Blood type: ${medical.bloodType}',
    if (medical.allergies.isNotEmpty) 'Allergies: ${medical.allergies}',
    if (medical.conditions.isNotEmpty) 'Conditions: ${medical.conditions}',
    if (medical.medications.isNotEmpty) 'Medications: ${medical.medications}',
    if (medical.emergencyNote.isNotEmpty) 'Note: ${medical.emergencyNote}',
  ];
  // vCard NOTE uses \n for line breaks (escaped as literal "\n").
  final note = noteParts.isEmpty
      ? 'Vanguard emergency profile'
      : 'VANGUARD EMERGENCY PROFILE\\n${noteParts.join('\\n')}';

  String esc(String v) =>
      v.replaceAll('\\', '\\\\').replaceAll(',', '\\,').replaceAll(';', '\\;');

  final lines = <String>[
    'BEGIN:VCARD',
    'VERSION:3.0',
    'FN:${esc(name)}',
    'N:${esc(name)};;;;',
    if (user.phone != null && user.phone!.isNotEmpty)
      'TEL;TYPE=CELL:${esc(user.phone!)}',
    if (user.email.isNotEmpty) 'EMAIL:${esc(user.email)}',
    'NOTE:${esc(note)}',
    'END:VCARD',
  ];

  return lines.join('\n');
}
