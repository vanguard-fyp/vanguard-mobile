import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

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
      await context.read<AuthCubit>().resetPassword(_newPasswordController.text);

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
          "Failed to update password: $e",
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
        title: const Text("Change Password"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Image.asset('assets/images/password-lock.png'),

              const SizedBox(height: 10),

              CustomInputField(
                label: 'Current Password',
                controller: _currentPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
                fillColor: theme.surface.withValues(alpha: 0.1),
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
                fillColor: theme.surface.withValues(alpha: 0.1),
                validator: (val) => val == null || val.length < 6
                    ? "Minimum 6 characters"
                    : null,
              ),

              const SizedBox(height: 16),

              CustomInputField(
                label: 'Confirm New Password',
                controller: _confirmPasswordController,
                obscureText: true,
                prefixIcon: Icons.lock,
                fillColor: theme.surface.withValues(alpha: 0.1),
                validator: (val) =>
                    val == null || val.isEmpty ? "Confirm your password" : null,
              ),

              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updatePassword,
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("Update Password"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
