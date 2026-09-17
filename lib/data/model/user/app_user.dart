import 'package:supabase_flutter/supabase_flutter.dart';

class AppUser {
  final String id;
  final String email;
  final String? displayName;
  final bool emailVerified;
  final String? phone;
  final String? profileLink;
  final String role;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? lastActive;

  // Extended backend fields (nullable; populated from backend users table)
  final String? agency;
  final String? status; // 'active' | 'inactive'

  const AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.emailVerified = false,
    this.phone,
    this.profileLink,
    required this.role,
    required this.createdAt,
    this.updatedAt,
    this.lastActive,
    this.agency,
    this.status,
  });

  factory AppUser.fromSupabase(User user) {
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: user.userMetadata?['name'] ?? '',
      emailVerified: user.emailConfirmedAt != null,
      phone: user.userMetadata?['phone'] ?? '',
      profileLink: user.userMetadata?['profile_link'],
      role: user.userMetadata?['role'] ?? user.role ?? '',
      createdAt: DateTime.parse(user.createdAt.toString()),
      updatedAt: user.updatedAt != null
          ? DateTime.tryParse(user.updatedAt!)
          : null,
      lastActive: user.lastSignInAt != null
          ? DateTime.tryParse(user.lastSignInAt!)
          : null,
      agency: user.userMetadata?['agency'] as String?,
      status: user.userMetadata?['status'] as String?,
    );
  }

  String get displayNameOrEmail {
    if (displayName != null && displayName!.isNotEmpty) {
      return displayName!;
    }
    return email.contains('@') ? email.split('@').first : email;
  }

  AppUser copyWith({
    String? id,
    String? email,
    String? displayName,
    bool? emailVerified,
    String? phone,
    String? profileLink,
    String? role,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastActive,
    String? agency,
    String? status,
  }) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      emailVerified: emailVerified ?? this.emailVerified,
      phone: phone ?? this.phone,
      profileLink: profileLink ?? this.profileLink,
      role: role ?? this.role,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastActive: lastActive ?? this.lastActive,
      agency: agency ?? this.agency,
      status: status ?? this.status,
    );
  }
}
