import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/service/auth/auth_service.dart';
import 'package:vanguard_mobile/domain/auth/mfa_result.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.error,
    this.needsMfaFactorId,
  });

  final AppUser? user;
  final bool isLoading;
  final String? error;
  final String? needsMfaFactorId;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    AppUser? user,
    bool clearUser = false,
    bool? isLoading,
    String? error,
    bool clearError = false,
    String? needsMfaFactorId,
    bool clearMfa = false,
  }) {
    return AuthState(
      user: clearUser ? null : user ?? this.user,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
      needsMfaFactorId: clearMfa
          ? null
          : needsMfaFactorId ?? this.needsMfaFactorId,
    );
  }
}

/// Owns authentication state for both local demo data and the future API mode.
/// UI widgets only use this cubit; they never access Supabase directly.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._mode) : super(const AuthState());

  final AppDataMode _mode;
  AuthService? _service;

  AuthService get _apiService {
    return _service ??= AuthService(Supabase.instance.client);
  }

  Future<AppUser?> login(String email, String password) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final user = _mode == AppDataMode.mock
          ? _mockUser(email)
          : await _apiService.login(email, password);
      emit(AuthState(user: user));
      return user;
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: error.toString()));
      rethrow;
    }
  }

  Future<AppUser?> register(
    String email,
    String password, {
    String? name,
    String? phone,
  }) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final user = _mode == AppDataMode.mock
          ? _mockUser(email)
          : await _apiService.register(
              email,
              password,
              name: name,
              phone: phone,
            );
      emit(AuthState(user: user));
      return user;
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: error.toString()));
      rethrow;
    }
  }

  /// Signs in with Google. In mock mode this returns a demo Google user so the
  /// UI can proceed into the profile-completion flow. In API mode this should
  /// call the Supabase OAuth flow (wired up later); for now it surfaces a clear
  /// error rather than silently succeeding.
  Future<AppUser?> signInWithGoogle({bool isSignUp = false}) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      if (_mode == AppDataMode.mock) {
        final user = _mockGoogleUser();
        emit(AuthState(user: user));
        return user;
      }
      // Live: Supabase Google OAuth (via AuthService.signInWithGoogle).
      final user = await _apiService.signInWithGoogle(isSignUp: isSignUp);
      emit(AuthState(user: user));
      return user;
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: error.toString(), clearUser: true));
      rethrow;
    }
  }

  Future<void> logout() async {
    if (_mode == AppDataMode.api) await _apiService.logout();
    emit(const AuthState());
  }

  Future<void> forgotPassword(String email) async {
    if (_mode == AppDataMode.api) await _apiService.sendPasswordReset(email);
  }

  Future<void> resetPassword(String password) async {
    if (_mode == AppDataMode.api) await _apiService.updatePassword(password);
  }

  /// Changes the password after the current password has been confirmed.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_mode == AppDataMode.api) {
      await _apiService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    }
  }

  void setMfaFactor(String? factorId) {
    emit(
      state.copyWith(needsMfaFactorId: factorId, clearMfa: factorId == null),
    );
  }

  /// Sync the in-memory user after a profile update (name, phone, avatar)
  /// without requiring a full re-login.
  void updateUser(AppUser updatedUser) {
    emit(state.copyWith(user: updatedUser));
  }

  Future<void> updateProfile({String? name, String? phone}) async {
    final current = state.user;
    if (current == null) return;
    if (_mode == AppDataMode.api) {
      final updated = await _apiService.updateProfile(
        user: current,
        displayName: name,
        phone: phone,
      );
      emit(state.copyWith(user: updated));
    } else {
      final updated = current.copyWith(
        displayName: name ?? current.displayName,
        phone: phone ?? current.phone,
      );
      emit(state.copyWith(user: updated));
    }
  }

  Future<void> verifyMfa({
    required String factorId,
    required String code,
  }) async {
    if (_mode == AppDataMode.api) {
      final challenge = await _apiService.createChallenge(factorId);
      await _apiService.verifyTotp(
        factorId: factorId,
        challengeId: challenge.id,
        code: code,
      );
    }
    // After successful verification, load the authenticated user so that
    // isAuthenticated becomes true. Without this the router sees user == null
    // and immediately redirects back to /login.
    final user = _mode == AppDataMode.api
        ? _apiService.currentUser
        : _mockUser('demo@vanguard.local');
    emit(AuthState(user: user));
  }

  // ---------------------------------------------------------------------------
  // MFA methods
  // ---------------------------------------------------------------------------

  /// Enrolls a new TOTP factor and returns [MfaEnrollResult] containing the
  /// factor ID and an `otpauth://` QR URI for display.
  Future<MfaEnrollResult> enrollMfaTotp() async {
    if (_mode == AppDataMode.mock) {
      return const MfaEnrollResult(
        factorId: 'mock-factor-id',
        qrUri: 'otpauth://totp/Vanguard:demo@vanguard.local?secret=JBSWY3DPEHPK3PXP&issuer=Vanguard',
      );
    }
    final res = await _apiService.enrollTotp(
      issuer: _apiService.currentUser?.email ?? 'Vanguard',
    );
    return MfaEnrollResult(factorId: res.id, qrUri: res.totp?.uri);
  }

  /// Creates a challenge for the given factor and returns the challenge ID.
  Future<String> createMfaChallenge(String factorId) async {
    if (_mode == AppDataMode.mock) return 'mock-challenge';
    final res = await _apiService.createChallenge(factorId);
    return res.id;
  }

  /// Verifies a TOTP code against an existing challenge.
  Future<void> verifyMfaTotp({
    required String factorId,
    required String challengeId,
    required String code,
  }) async {
    if (_mode == AppDataMode.mock) {
      await Future.delayed(const Duration(seconds: 1));
      return;
    }
    await _apiService.verifyTotp(
      factorId: factorId,
      challengeId: challengeId,
      code: code,
    );
  }

  /// Lists all enrolled MFA factors. Returns an empty list in mock mode.
  Future<List<dynamic>> listMfaFactors() async {
    if (_mode == AppDataMode.mock) return [];
    final res = await _apiService.listFactors();
    return res.all;
  }

  /// Disables (unenrolls) the given MFA factor. No-op in mock mode.
  Future<void> disableMfaFactor(String factorId) async {
    if (_mode == AppDataMode.mock) return;
    await _apiService.unenroll(factorId);
  }

  // ---------------------------------------------------------------------------

  AppUser _mockUser(String email) {
    final normalizedEmail = email.isEmpty ? 'demo@vanguard.local' : email;
    return AppUser(
      id: 'mock-user',
      email: normalizedEmail,
      displayName: normalizedEmail.split('@').first,
      emailVerified: true,
      phone: '+60123456789',
      role: 'citizen',
      status: 'active',
      createdAt: DateTime.now(),
    );
  }

  AppUser _mockGoogleUser() {
    return AppUser(
      id: 'mock-google-user',
      email: 'demo.google@vanguard.local',
      displayName: 'Google User',
      emailVerified: true,
      phone: '',
      role: 'citizen',
      status: 'active',
      createdAt: DateTime.now(),
    );
  }
}
