import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/primary_button.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 2,
        shadowColor: theme.colorScheme.primary,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(Icons.verified_user, size: 48, color: Colors.green),
              const SizedBox(height: 12),
              const Text(
                "Two-Factor Authentication Enabled",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                "Your account is protected using an authenticator app.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),

              ListTile(
                leading: const Icon(Icons.security),
                title: const Text("Authenticator App (TOTP)"),
                trailing: Chip(
                  label: const Text("Active"),
                  backgroundColor: Colors.green.shade100,
                  labelStyle: TextStyle(color: theme.colorScheme.primary),
                ),
              ),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: disabling ? null : () => disableMfa(factor.id),
                  child: disabling
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Disable MFA"),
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
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                style: TextStyle(color: Colors.grey.shade600),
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
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: theme.colorScheme.onSurface),
                  ),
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
          enrolling
              ? Lottie.asset('assets/lottie/loading_paperplane.json')
              : Image.asset('assets/images/2fa.png'),
          const SizedBox(height: 25),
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
        title: const Text("Two-Factor Authentication"),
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
