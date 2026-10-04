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

  Future<AppUser> register(
    String email,
    String password, {
    String? name,
    String? phone,
  }) async {
    final response = await _supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        if (name != null && name.isNotEmpty) 'name': name,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        'role': 'Citizen Reporter',
      },
    );

    final user = response.user;
    if (user == null) throw Exception('Registration failed');

    await _supabase.from('users').upsert({
      'id': user.id,
      'name': name ?? '',
      'email': email,
      'phone_number': phone,
      'agency': 'Public Citizen',
      'role': 'Citizen Reporter',
      'status': 'Active',
    }, onConflict: 'id');

    return AppUser.fromSupabase(user);
  }

  Future<void> logout() async => await _supabase.auth.signOut();

  // Google Sign In
  Future<AppUser?> signInWithGoogle({bool isSignUp = false}) async {
    try {
      final webClientId = dotenv.env['FLUTTER_SUPABASE_GOOGLE_WEBCLIENT'];
      final androidClientId =
          dotenv.env['FLUTTER_SUPABASE_GOOGLE_ANDROIDCLIENT'];

      await _googleSignIn.initialize(
        // On Android with Google Identity (Credential Manager), clientId must not be set;
        // serverClientId is used to request the ID token.
        clientId: kIsWeb
            ? webClientId
            : (Platform.isAndroid ? null : androidClientId),
        serverClientId: webClientId,
      );

      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();
      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;

      if (idToken == null) {
        throw Exception(
          "Google Sign-In did not return an ID token. Ensure Web Client ID is configured in Google Cloud Console.",
        );
      }

      final response = await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );

      final user = response.user;
      if (user == null) {
        throw Exception("Google Sign-In failed with Supabase authentication.");
      }

      // Check if this user already exists in the public `users` table with completed registration
      final existingRow = await _supabase
          .from('users')
          .select('id, name, phone_number')
          .eq('id', user.id)
          .maybeSingle();

      final bool isExistingUser =
          existingRow != null &&
          (existingRow['phone_number'] as String? ?? '').trim().isNotEmpty;

      // If user is logging in (not signing up) but has not registered an account before:
      if (!isSignUp && !isExistingUser) {
        await _supabase.auth.signOut();
        throw Exception(
          "No Vanguard account found with this Google account. Please sign up first.",
        );
      }

      // Update auth user metadata
      await _supabase.auth.updateUser(
        UserAttributes(
          data: {
            'name': googleUser.displayName ?? user.userMetadata?['name'] ?? '',
            'profileLink':
                googleUser.photoUrl ?? user.userMetadata?['profileLink'] ?? '',
          },
        ),
      );

      // Upsert base user record without wiping existing phone
      await _supabase.from('users').upsert({
        'id': user.id,
        'name':
            existingRow?['name'] ??
            googleUser.displayName ??
            user.userMetadata?['name'] ??
            '',
        'email': user.email ?? '',
        if (existingRow?['phone_number'] != null)
          'phone_number': existingRow!['phone_number'],
        'agency': 'Public Citizen',
        'role': 'Citizen Reporter',
        'status': 'Active',
      }, onConflict: 'id');

      final appUser = AppUser.fromSupabase(_supabase.auth.currentUser!);
      return appUser.copyWith(
        displayName:
            existingRow?['name'] ??
            googleUser.displayName ??
            appUser.displayName,
        status: isExistingUser ? 'existing' : 'new_google',
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      throw Exception(
        "Google Sign-In was interrupted: ${e.description ?? e.code.name}",
      );
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('canceled') || msg.contains('cancelled')) return null;
      if (msg.startsWith('Exception: ')) {
        throw Exception(msg.replaceFirst('Exception: ', ''));
      }
      throw Exception("Google Sign-In failed: $msg");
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
      // Public bucket 'avatars' (see supabase/schema.sql). A per-user path
      // keeps one avatar per user; upsert overwrites the previous file.
      final storage = _supabase.storage.from('avatars');
      final fileName = '${user.id}/avatar.jpg';

      // Upload new avatar if provided.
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

        // Cache-bust so the UI reloads the new image (same path each time).
        avatarUrl =
            '${storage.getPublicUrl(fileName)}?v=${DateTime.now().millisecondsSinceEpoch}';
      }

      // Step 1: Update Supabase Auth user metadata (requires the user's own JWT).
      final metadataUpdate = <String, dynamic>{};
      if (displayName != null) metadataUpdate['name'] = displayName;
      if (avatarUrl != null) metadataUpdate['profile_link'] = avatarUrl;
      if (phone != null) metadataUpdate['phone'] = phone;

      UserResponse? response;
      if (metadataUpdate.isNotEmpty) {
        response = await _supabase.auth.updateUser(
          UserAttributes(data: metadataUpdate),
        );
        if (response.user == null) {
          throw Exception('Failed to update profile');
        }
      }

      // Step 2: Keep the public `users` row in sync.
      // `name` is NOT NULL in the schema so always supply a non-null value.
      // Use an admin (service_role) client if available so we bypass RLS;
      // fall back to a targeted UPDATE (never INSERT) so the user's own
      // RLS policy (which allows UPDATE on their own row) is sufficient.
      final adminClient = _adminClient();

      if (adminClient != null) {
        const validRoles = {'Citizen Reporter', 'Responder', 'Admin'};
        final safeRole = validRoles.contains(user.role) ? user.role : 'Citizen Reporter';
        await adminClient.from('users').upsert({
          'id': user.id,
          'email': user.email,
          'name':
              displayName ?? user.displayName ?? user.email.split('@').first,
          'phone_number': ?phone,
          'role': safeRole,
          'status': 'Active',
        }, onConflict: 'id');
      } else {
        // No service key — UPDATE only (the row was created on registration).
        // This will not throw if the row doesn't exist; it just updates 0 rows.
        await _supabase
            .from('users')
            .update({
              'name':
                  displayName ??
                  user.displayName ??
                  user.email.split('@').first,
              'phone_number': ?phone,
            })
            .eq('id', user.id);
      }

      // Return refreshed AppUser (use response if we updated auth, else
      // reconstruct from the current session which still reflects the latest state).
      final currentUser = response?.user ?? _supabase.auth.currentUser;
      if (currentUser == null) {
        throw Exception('Session expired. Please sign in again.');
      }

      // If we got a new avatar URL, inject it into the returned user since
      // AppUser.fromSupabase reads 'profile_link' from metadata which may not
      // refresh instantly on the same auth session object.
      final baseUser = AppUser.fromSupabase(currentUser);
      return avatarUrl != null
          ? baseUser.copyWith(profileLink: avatarUrl)
          : baseUser;
    } catch (e) {
      rethrow;
    }
  }

  /// Returns a Supabase client authenticated with the service-role key when
  /// the key is available in the environment. Falls back to null (caller uses
  /// the regular user-scoped client) when the key is absent.
  SupabaseClient? _adminClient() {
    final serviceKey =
        dotenv.env['FLUTTER_SUPABASE_SERVICE_ROLE_KEY'] ??
        dotenv.env['SUPABASE_SERVICE_ROLE_KEY'];
    final url =
        dotenv.env['FLUTTER_SUPABASE_PROJECT_URL'] ??
        dotenv.env['SUPABASE_URL'] ??
        '';
    if (serviceKey == null || serviceKey.isEmpty || url.isEmpty) return null;
    try {
      return SupabaseClient(url, serviceKey);
    } catch (_) {
      return null;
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
