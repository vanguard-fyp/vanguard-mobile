import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/primary_button.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/security_hero.dart';

class TwoFactorPage extends StatefulWidget {
  const TwoFactorPage({super.key});

  @override
  State<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends State<TwoFactorPage> {
  String? qrCode;
  String? factorId;
  String? challengeId;

  final codeController = TextEditingController();

  bool enrolling = false;
  bool verifying = false;
  bool disabling = false;
  bool loadingFactors = true;

  List<dynamic> factors = [];

  @override
  void initState() {
    super.initState();
    loadMfaStatus();
  }

  // =========================
  // LOAD MFA STATUS
  // =========================
  Future<void> loadMfaStatus() async {
    try {
      final res = await context.read<AuthCubit>().listMfaFactors();
      setState(() {
        factors = res;
      });
    } catch (_) {
      showCustomSnackbar(context, "Failed to load MFA status", isError: true);
    } finally {
      setState(() => loadingFactors = false);
    }
  }

  // =========================
  // START MFA ENROLLMENT
  // =========================
  Future<void> startEnroll() async {
    setState(() => enrolling = true);

    try {
      final res = await context.read<AuthCubit>().enrollMfaTotp();

      setState(() {
        factorId = res.factorId;
        qrCode = res.qrUri;
      });
    } catch (e) {
      showCustomSnackbar(context, "Enroll failed", isError: true);
    } finally {
      setState(() => enrolling = false);
    }
  }

  // =========================
  // VERIFY MFA CODE
  // =========================
  Future<void> verifyCode() async {
    if (factorId == null) return;

    setState(() => verifying = true);

    try {
      final challenge = await context.read<AuthCubit>().createMfaChallenge(
        factorId!,
      );

      challengeId = challenge;

      await context.read<AuthCubit>().verifyMfaTotp(
        factorId: factorId!,
        challengeId: challengeId!,
        code: codeController.text.trim(),
      );

      showCustomSnackbar(context, "MFA enabled successfully", isError: false);

      codeController.clear();
      qrCode = null;
      factorId = null;

      await loadMfaStatus();
    } catch (_) {
      showCustomSnackbar(context, "Invalid verification code", isError: true);
    } finally {
      setState(() => verifying = false);
    }
  }

  // =========================
  // DISABLE MFA
  // =========================
  Future<void> disableMfa(String id) async {
    setState(() => disabling = true);

    try {
      await context.read<AuthCubit>().disableMfaFactor(id);

      showCustomSnackbar(context, "MFA disabled", isError: false);
      await loadMfaStatus();
    } catch (_) {
      showCustomSnackbar(context, "Failed to disable MFA", isError: true);
    } finally {
      setState(() => disabling = false);
    }
  }

  // =========================
  // UI STATE DECIDER
  // =========================
  Widget _buildBody(ThemeData theme) {
    if (factors.isNotEmpty && qrCode == null) {
      return _mfaEnabledUi(theme);
    }

    if (qrCode != null) {
      return _mfaEnrollVerifyUi(theme);
    }

    return _mfaIntroUi();
  }

  // =========================
  // MFA ENABLED UI
  // =========================
  Widget _mfaEnabledUi(ThemeData theme) {
    final factor = factors.first;

    return SizedBox(
      height: 350,
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTint.of(context, AppTone.aid).bg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_user_rounded,
                  size: 30,
                  color: AppTint.of(context, AppTone.aid).ink,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                "Two-factor authentication is on",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                "Your account is protected using an authenticator app.",
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),

              ListTile(
                leading: Icon(
                  Icons.phonelink_lock_rounded,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                title: const Text("Authenticator app"),
                trailing: Chip(
                  label: const Text("Active"),
                  backgroundColor: AppTint.of(context, AppTone.aid).bg,
                  labelStyle: TextStyle(
                    color: AppTint.of(context, AppTone.aid).ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.criticalBrick.withValues(
                      alpha: 0.12,
                    ),
                    foregroundColor: AppColors.criticalBrick,
                  ),
                  onPressed: disabling ? null : () => disableMfa(factor.id),
                  child: disabling
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Turn off two-factor"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================
  // ENROLL + VERIFY UI
  // =========================
  Widget _mfaEnrollVerifyUi(ThemeData theme) {
    return SizedBox(
      height: 550,
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Text(
                "Scan QR Code",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                "Use Google Authenticator, Microsoft Authenticator, or Authy",
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),

              // QR
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: QrImageView(data: qrCode!, size: 220, gapless: false),
                ),
              ),

              const SizedBox(height: 24),

              // OTP input
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  letterSpacing: 6,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: "6-digit verification code",
                  counterText: "",
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),

              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: verifying ? null : verifyCode,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: verifying
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          "Verify & Enable 2FA",
                          style: TextStyle(fontSize: 16),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================
  // INTRO UI
  // =========================
  Widget _mfaIntroUi() {
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 12),
          SecurityHero(
            icon: Icons.phonelink_lock_rounded,
            badges: const [Icons.pin_rounded, Icons.verified_user_rounded],
            busy: enrolling,
            title: enrolling ? 'Setting up…' : 'Add a second step to sign in',
            subtitle: enrolling
                ? 'Preparing your authenticator QR code.'
                : 'Even if someone learns your password, they will also '
                      'need a code from your authenticator app.',
          ),
          const SizedBox(height: 28),
          enrolling
              ? const SizedBox.shrink()
              : PrimaryButton(
                  onPressed: enrolling ? null : startEnroll,
                  btnText: "Enable MFA",
                  isLoading: enrolling,
                ),
        ],
      ),
    );
  }

  // =========================
  // BUILD
  // =========================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text("Two-factor authentication"),
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: () => context.pop(),
        ),
      ),
      body: loadingFactors
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(20),
              child: _buildBody(theme),
            ),
    );
  }
}
