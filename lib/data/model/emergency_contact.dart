class EmergencyContact {
  final String id;
  final String name;
  final String phoneNumber;
  final String relationship;
  final String? avatarUrl;

  EmergencyContact({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.relationship,
    this.avatarUrl,
  });

  factory EmergencyContact.fromSupabase(Map<String, dynamic> emergencyContact) {
    return EmergencyContact(
      id: emergencyContact['id'],
      name: emergencyContact['name'],
      phoneNumber: emergencyContact['phone_number'],
      relationship: emergencyContact['relationship'],
      avatarUrl: emergencyContact['avatar_url'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'phone_number': phoneNumber,
      'relationship': relationship,
      'avatar_url': avatarUrl,
    };
  }

  EmergencyContact copyWith({
    String? name,
    String? phoneNumber,
    String? relationship,
    String? avatarUrl,
  }) {
    return EmergencyContact(
      id: id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      relationship: relationship ?? this.relationship,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}
