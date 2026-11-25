import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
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
    await _rejectInactive(user.id);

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

  /// Signs out and refuses the login when an admin has deactivated the account.
  Future<void> _rejectInactive(String userId) async {
    final row = await _supabase
        .from('users')
        .select('status')
        .eq('id', userId)
        .maybeSingle();
    if (row?['status'] == 'Inactive') {
      await _supabase.auth.signOut();
      throw Exception(
        'This account has been deactivated. Please contact your administrator.',
      );
    }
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
          .select('id, name, phone_number, status')
          .eq('id', user.id)
          .maybeSingle();

      final bool isExistingUser =
          existingRow != null &&
          (existingRow['phone_number'] as String? ?? '').trim().isNotEmpty;

      if (existingRow?['status'] == 'Inactive') {
        await _supabase.auth.signOut();
        throw Exception(
          'This account has been deactivated. Please contact your administrator.',
        );
      }

      // If user is logging in (not signing up) but has not registered an account before:
      if (!isSignUp && !isExistingUser) {
        await _supabase.auth.signOut();
        throw Exception(
          "No Vanguard account found with this Google account. Please sign up first.",
        );
      }

      // MFA
      final aal = _supabase.auth.mfa.getAuthenticatorAssuranceLevel();
      if (aal.currentLevel != AuthenticatorAssuranceLevels.aal2) {
        final factors = await _supabase.auth.mfa.listFactors();
        if (factors.totp.isNotEmpty) {
          throw ForceMfaException(factors.totp.first.id);
        }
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

      final displayName =
          existingRow?['name'] ??
          googleUser.displayName ??
          user.userMetadata?['name'] ??
          '';
      if (existingRow != null) {
        // Existing account: role, status and agency are server-managed (an
        // officer signing in here must not be turned into a citizen).
        await _supabase
            .from('users')
            .update({'name': displayName, 'email': user.email ?? ''})
            .eq('id', user.id);
      } else {
        await _supabase.from('users').insert({
          'id': user.id,
          'name': displayName,
          'email': user.email ?? '',
          'agency': 'Public Citizen',
          'role': 'Citizen Reporter',
          'status': 'Active',
        });
      }

      final appUser = AppUser.fromSupabase(_supabase.auth.currentUser!);
      return appUser.copyWith(
        displayName:
            existingRow?['name'] ??
            googleUser.displayName ??
            appUser.displayName,
        status: isExistingUser ? 'existing' : 'new_google',
      );
    } on ForceMfaException {
      rethrow; // the login/register page routes this to /mfa-verify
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

  /// Changes the password of the signed-in user after confirming the current
  /// password.
  ///
  /// The current password is checked on a separate, throw-away client so the
  /// signed-in session (including an MFA-verified session) is left untouched.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _supabase.auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw const AuthException(
        'Your session has expired. Please sign in again.',
      );
    }

    final hasPassword = (user.identities ?? const <UserIdentity>[])
        .any((identity) => identity.provider == 'email');
    if (!hasPassword) {
      throw const AuthException(
        'This account signs in with Google, so it has no password to change.',
      );
    }

    final verifier = SupabaseClient(
      AppConfig.supabaseUrl,
      AppConfig.supabaseAnonKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      await verifier.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } on AuthException catch (e) {
      if (e.code == 'invalid_credentials' || e.statusCode == '400') {
        throw const AuthException('Current password is incorrect.');
      }
      rethrow;
    } finally {
      try {
        await verifier.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      await verifier.dispose();
    }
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
        avatarUrl ='${storage.getPublicUrl(fileName)}?v=${DateTime.now().millisecondsSinceEpoch}';
      }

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

      final updated = await _supabase
          .from('users')
          .update({
            'name':
                displayName ?? user.displayName ?? user.email.split('@').first,
            'phone_number': ?phone,
          })
          .eq('id', user.id)
          .select('id');
      if (updated.isEmpty) {
        throw StateError('Your profile could not be updated. Please retry.');
      }

      final currentUser = response?.user ?? _supabase.auth.currentUser;
      if (currentUser == null) {
        throw Exception('Session expired. Please sign in again.');
      }

      // If we got a new avatar URL, inject it into the returned user
      final baseUser = AppUser.fromSupabase(currentUser);
      return avatarUrl != null
          ? baseUser.copyWith(profileLink: avatarUrl)
          : baseUser;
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
