import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/service/auth/mfa_exception.dart';

class AuthService {
  final SupabaseClient _supabase;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  AuthService(this._supabase);

  AppUser? get currentUser {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;
    return AppUser.fromSupabase(user);
  }

  Future<AppUser> login(String email, String password) async {
    final response = await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.user;
    if (user == null) throw Exception('Login failed');

    // List MFA factors
    final mfaResponse = await _supabase.auth.mfa.listFactors();

    // Check if user has TOTP enabled
    if (mfaResponse.totp.isNotEmpty) {
      final totpFactor = mfaResponse.totp.first;
      // Force MFA
      throw ForceMfaException(totpFactor.id);
    }

    return AppUser.fromSupabase(user);
  }

  // Future<AppUser> register(
  //   String email,
  //   String password, {
  //   String? name,
  // }) async {
  //   final response = await _supabase.auth.signUp(
  //     email: email,
  //     password: password,
  //   );
  //   final user = response.user;
  //   if (user == null) throw Exception('Registration failed');
  //   return AppUser.fromSupabase(user);
  // }

  Future<AppUser> register(String email, String password) async {
    final response = await _supabase.functions.invoke(
      'create-user',
      body: {'email': email, 'password': password},
    );

    final dynamic rawData = response.data;

    if (rawData == null) {
      throw Exception('Empty response from server');
    }

    final Map<String, dynamic> data = rawData is String
        ? jsonDecode(rawData)
        : Map<String, dynamic>.from(rawData);

    if (data['error'] != null) {
      throw Exception(data['error']);
    }

    final dynamic userRaw = data['user'];
    final Map<String, dynamic> user = userRaw is String
        ? jsonDecode(userRaw)
        : Map<String, dynamic>.from(userRaw);

    return AppUser(
      id: user['id'],
      email: user['email'],
      displayName: user['user_metadata']?['name'] ?? '',
      emailVerified: user['email_confirmed_at'] != null,
      role: user['role'] ?? 'user',
      createdAt: DateTime.parse(user['created_at']),
    );
  }

  Future<void> logout() async => await _supabase.auth.signOut();

  // Google Sign In
  Future<AppUser?> signInWithGoogle() async {
    try {
      await _googleSignIn.initialize(
        clientId: dotenv.env['FLUTTER_SUPABASE_GOOGLE_ANDROIDCLIENT'],
        serverClientId: dotenv.env['FLUTTER_SUPABASE_GOOGLE_WEBCLIENT'],
      );

      // Use cache session if user signed in before
      await _googleSignIn.attemptLightweightAuthentication();

      final GoogleSignInAccount googleUser = await _googleSignIn
          .authenticate();

      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;

      if (idToken == null) {
        throw Exception("Failed to get google tokens");
      }

      final response = await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );

      final user = response.user;
      if (user == null) throw Exception("Google Sign-In failed");

      // Write to metadata
      await _supabase.auth.updateUser(
        UserAttributes(
          data: {
            'name': googleUser.displayName ?? user.userMetadata?['name'] ?? '',
            'profileLink':
                googleUser.photoUrl ?? user.userMetadata?['profileLink'] ?? '',
          },
        ),
      );

      return AppUser.fromSupabase(_supabase.auth.currentUser!);
    } on GoogleSignInException catch (e) {
      throw Exception("Google Sign in Fail: $e");
    }
  }

  Future<void> sendPasswordReset(String email) async {
    await _supabase.auth.resetPasswordForEmail(
      email,
      redirectTo: kIsWeb
          ? dotenv.env['FLUTTER_SUPABASE_RESET_PASSWORD_ROUTE_WEB']
          : dotenv.env['FLUTTER_SUPABASE_RESET_PASSWORD_ROUTE'],
    );
  }

  Future<void> updatePassword(String newPassword) async {
    await _supabase.auth.updateUser(UserAttributes(password: newPassword));
  }

  Stream<AuthState> authStateChanges() {
    return _supabase.auth.onAuthStateChange;
  }

  Future<AppUser> updateProfile({
    required AppUser user,
    String? displayName,
    String? phone,
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    String? avatarUrl;

    try {
      final storage = _supabase.storage.from('profile');

      final fileName = 'avatars/${user.id}/avatar.jpg';

      // Delete existing avatar
      if (user.profileLink != null && user.profileLink!.isNotEmpty) {
        try {
          final uri = Uri.parse(user.profileLink!);
          final path = uri.pathSegments.skip(1).join('/');
          if (path.isNotEmpty) {
            await storage.remove([path]);
          }
        } catch (e) {
          throw Exception(e.toString());
        }
      }

      // Upload new avatar if provided
      if (imageFile != null || imageBytes != null) {
        if (imageFile != null) {
          await storage.upload(
            fileName,
            imageFile,
            fileOptions: const FileOptions(upsert: true),
          );
        } else if (imageBytes != null) {
          await storage.uploadBinary(
            fileName,
            imageBytes,
            fileOptions: const FileOptions(upsert: true),
          );
        }

        avatarUrl = storage.getPublicUrl(fileName);
      }

      // Update user metadata
      final response = await _supabase.auth.updateUser(
        UserAttributes(
          data: {
            'name': ?displayName,
            'profile_link': ?avatarUrl,
            'phone': ?phone,
          },
        ),
      );

      if (response.user == null) {
        throw Exception('Failed to update profile');
      }

      return AppUser.fromSupabase(response.user!);
    } catch (e) {
      rethrow;
    }
  }

  // Start TOTP MFA enrollment
  Future<AuthMFAEnrollResponse> enrollTotp({String issuer = 'Vanguard'}) async {
    final response = await _supabase.auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: issuer,
    );
    return response;
  }

  // Create a challenge (optional separate step before verify)
  Future<AuthMFAChallengeResponse> createChallenge(String factorId) async {
    final response = await _supabase.auth.mfa.challenge(factorId: factorId);
    return response;
  }

  // Verify the TOTP code
  Future<AuthMFAVerifyResponse> verifyTotp({
    required String factorId,
    required String challengeId,
    required String code,
  }) async {
    final response = await _supabase.auth.mfa.verify(
      factorId: factorId,
      challengeId: challengeId,
      code: code,
    );
    return response;
  }

  // List enrolled factors
  Future<AuthMFAListFactorsResponse> listFactors() async {
    final response = await _supabase.auth.mfa.listFactors();
    return response;
  }

  // Unenroll (disable) a factor
  Future<void> unenroll(String factorId) async {
    await _supabase.auth.mfa.unenroll(factorId);
  }

  // Disable MFA
  Future<void> disableMfa(String factorId) async {
    await _supabase.auth.mfa.unenroll(factorId);
  }
}
