import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/security_hero.dart';

class EditPassword extends StatefulWidget {
  const EditPassword({super.key});

  @override
  State<EditPassword> createState() => _EditPasswordState();
}

class _EditPasswordState extends State<EditPassword> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;

    if (_newPasswordController.text == _currentPasswordController.text) {
      showCustomSnackbar(
        context,
        "Password cannot be same as the current one",
        isError: true,
      );
      return;
    }

    if (_newPasswordController.text != _confirmPasswordController.text) {
      showCustomSnackbar(context, "Passwords do not match", isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      await context.read<AuthCubit>().changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );

      if (mounted) {
        showCustomSnackbar(
          context,
          "Password updated successfully",
          isError: false,
        );
      }
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    } catch (e) {
      if (mounted) {
        showCustomSnackbar(
          context,
          e is AuthException
              ? e.message
              : 'Failed to update password. Please try again.',
          isError: true,
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: Icon(Icons.chevron_left),
        ),
        title: const Text("Change password"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              const SizedBox(height: 8),
              const SecurityHero(
                icon: Icons.lock_reset_rounded,
                badges: [Icons.key_rounded, Icons.shield_rounded],
                title: 'Update your password',
                subtitle:
                    'Enter your current password, then choose a new one '
                    'with at least 8 characters.',
              ),

              const SizedBox(height: 28),

              CustomInputField(
                label: 'Current Password',
                controller: _currentPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
                fillColor: theme.surface,
                validator: (val) => val == null || val.isEmpty
                    ? "Enter current password"
                    : null,
              ),

              const SizedBox(height: 16),
              CustomInputField(
                label: 'New Password',
                controller: _newPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock,
                fillColor: theme.surface,
                validator: (val) => val == null || val.length < 8
                    ? "Use at least 8 characters"
                    : null,
              ),

              const SizedBox(height: 16),

              CustomInputField(
                label: 'Confirm New Password',
                controller: _confirmPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock,
                fillColor: theme.surface,
                validator: (val) =>
                    val == null || val.isEmpty ? "Confirm your password" : null,
              ),

              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updatePassword,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("Update password"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
