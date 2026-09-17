import 'dart:convert';

/// A small, local-only medical profile shown to responders in an emergency.
///
/// Persisted on-device via [MedicalInfoStore]; never uploaded automatically.
class MedicalInfo {
  const MedicalInfo({
    this.fullName = '',
    this.bloodType = '',
    this.allergies = '',
    this.conditions = '',
    this.medications = '',
    this.emergencyNote = '',
  });

  final String fullName;
  final String bloodType;
  final String allergies;
  final String conditions;
  final String medications;
  final String emergencyNote;

  bool get isEmpty =>
      fullName.isEmpty &&
      bloodType.isEmpty &&
      allergies.isEmpty &&
      conditions.isEmpty &&
      medications.isEmpty &&
      emergencyNote.isEmpty;

  MedicalInfo copyWith({
    String? fullName,
    String? bloodType,
    String? allergies,
    String? conditions,
    String? medications,
    String? emergencyNote,
  }) {
    return MedicalInfo(
      fullName: fullName ?? this.fullName,
      bloodType: bloodType ?? this.bloodType,
      allergies: allergies ?? this.allergies,
      conditions: conditions ?? this.conditions,
      medications: medications ?? this.medications,
      emergencyNote: emergencyNote ?? this.emergencyNote,
    );
  }

  Map<String, dynamic> toJson() => {
    'full_name': fullName,
    'blood_type': bloodType,
    'allergies': allergies,
    'conditions': conditions,
    'medications': medications,
    'emergency_note': emergencyNote,
  };

  factory MedicalInfo.fromJson(Map<String, dynamic> json) => MedicalInfo(
    fullName: (json['full_name'] ?? '').toString(),
    bloodType: (json['blood_type'] ?? '').toString(),
    allergies: (json['allergies'] ?? '').toString(),
    conditions: (json['conditions'] ?? '').toString(),
    medications: (json['medications'] ?? '').toString(),
    emergencyNote: (json['emergency_note'] ?? '').toString(),
  );

  String encode() => jsonEncode(toJson());

  factory MedicalInfo.decode(String raw) =>
      MedicalInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  /// Common ABO/Rh blood types for the picker.
  static const bloodTypes = <String>[
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-',
  ];
}
