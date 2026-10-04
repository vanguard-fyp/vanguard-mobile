import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/presentation/views/legal/terms_privacy_page.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';

/// Step 1 of registration: email + password + confirm password + terms note.
///
/// Uses the standardized [CustomInputField] for every input so the auth forms
/// stay visually consistent with the login screen.
class RegisterStepAccount extends StatelessWidget {
  const RegisterStepAccount({
    super.key,
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    this.onGoogleSignIn,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final VoidCallback? onGoogleSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            key: const ValueKey('step1'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CustomInputField(
                label: 'Email Address',
                controller: emailController,
                obscureText: false,
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                hintText: 'you@example.com',
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Email is required';
                  if (!RegExp(r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,4}$')
                      .hasMatch(v)) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              CustomInputField(
                label: 'Password',
                controller: passwordController,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
                hintText: 'Min. 8 characters',
                validator: (v) {
                  if (v == null || v.length < 8) {
                    return 'Password must be at least 8 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              CustomInputField(
                label: 'Confirm Password',
                controller: confirmPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
                hintText: 'Re-enter password',
                validator: (v) {
                  if (v != passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Text(
                'By creating an account, you agree to our ',
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  color: theme.onSurfaceVariant,
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const TermsPrivacyPage()),
                ),
                child: Text(
                  'Terms & Privacy Policy',
                  style: GoogleFonts.nunito(
                    fontSize: 12,
                    color: theme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (onGoogleSignIn != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Divider(color: Colors.grey[400])),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    "Or",
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ),
                Expanded(child: Divider(color: Colors.grey[400])),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: Image.asset(
                  'assets/logo/google_logo.png',
                  width: 24,
                  height: 24,
                ),
                label: const Text(
                  'Sign up with Google',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onPressed: onGoogleSignIn,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.onSurface,
                  backgroundColor: theme.surface,
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: theme.primary.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  elevation: 0,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
