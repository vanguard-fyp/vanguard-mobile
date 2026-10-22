import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/presentation/views/legal/terms_privacy_page.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';

/// Step 1 of registration: email + password + confirm password, then the
/// terms note. (Continue with Google sits under the page's Continue button.)
///
/// Uses the standardized [CustomInputField] for every input so the auth forms
/// stay visually consistent with the login screen. The keyboard's Next key
/// walks the fields and Done on the last one submits the step ([onSubmit]).
class RegisterStepAccount extends StatelessWidget {
  const RegisterStepAccount({
    super.key,
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    this.autovalidateMode = AutovalidateMode.disabled,
    this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final AutovalidateMode autovalidateMode;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return Form(
      key: formKey,
      autovalidateMode: autovalidateMode,
      child: AutofillGroup(
        child: Column(
          key: const ValueKey('step-account'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomInputField(
              label: 'Email Address',
              controller: emailController,
              obscureText: false,
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              hintText: 'you@example.com',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: (v) {
                if (v == null || v.isEmpty) return 'Email is required';
                if (!RegExp(r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(v)) {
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
              hintText: 'At least 8 characters',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) {
                if (v == null || v.length < 8) {
                  return 'Use at least 8 characters';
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
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => onSubmit?.call(),
              validator: (v) {
                if (v != passwordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(
                text: 'By creating an account, you agree to our ',
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TermsPrivacyPage(),
                        ),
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
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontSize: 12,
                color: theme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
