import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/profile_management/edit_profile_cubit.dart';
import 'package:vanguard_mobile/domain/profile_management/edit_profile_state.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/info_card.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/profile_text_field.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

class EditProfilePage extends StatelessWidget {
  const EditProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => EditProfileCubit(
        mode: parseAppDataMode(dotenv.env['APP_DATA_MODE']),
        initialUser: ctx.read<AuthCubit>().state.user,
        onSaveSuccess: (updatedUser) {
          // Propagate the saved profile back into AuthCubit so the profile
          // page header and avatar reflect the change without a re-login.
          ctx.read<AuthCubit>().updateUser(updatedUser);
        },
      ),
      child: const _EditProfileBody(),
    );
  }
}

class _EditProfileBody extends StatefulWidget {
  const _EditProfileBody();

  @override
  State<_EditProfileBody> createState() => _EditProfileBodyState();
}

class _EditProfileBodyState extends State<_EditProfileBody> {
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    final user = context.read<EditProfileCubit>().state.user;

    _nameController = TextEditingController(
      text: (user?.displayName?.trim().isEmpty ?? true)
          ? user?.email.split('@').first
          : user?.displayName ?? '',
    );
    _emailController = TextEditingController(text: user?.email ?? '');
    _phoneController = TextEditingController(text: user?.phone ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocConsumer<EditProfileCubit, EditProfileState>(
      listenWhen: (prev, curr) => prev.isLoading && !curr.isLoading,
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Could not save your profile. Please try again.',
              ),
              backgroundColor: theme.colorScheme.error,
            ),
          );
        } else if (!state.hasUnsavedChanges && state.originalUser != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile updated successfully.')),
          );
        }
      },
      builder: (context, state) => _buildBody(context, theme, state),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    EditProfileState state,
  ) {
    final cubit = context.read<EditProfileCubit>();

    if (state.isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Lottie.asset('assets/lottie/loading.json'),
              const SizedBox(height: 15),
              const Text('Updating Profile...'),
            ],
          ),
        ),
      );
    }

    final user = state.user!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.chevron_left),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // AVATAR
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  CircleAvatar(
                    radius: 55,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: _avatar(state),
                  ),
                  IconButton.filled(
                    tooltip: 'Change photo',
                    onPressed: cubit.pickImage,
                    style: IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: theme.colorScheme.surfaceContainerHighest,
                        width: 3,
                      ),
                    ),
                    icon: const Icon(Icons.camera_alt_rounded, size: 20),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              Text(
                (state.originalUser?.displayName?.trim().isEmpty ?? true)
                    ? user.email.split('@').first
                    : user.displayName!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                user.email,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.hintColor,
                ),
              ),

              const SizedBox(height: 24),

              // ACCOUNT INFO
              InfoCard(
                title: 'Account',
                children: [
                  _infoRow(
                    theme,
                    Icons.calendar_today_outlined,
                    'Member Since',
                    '${user.createdAt.myr.day}/${user.createdAt.myr.month}/${user.createdAt.myr.year}',
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  _infoRow(
                    theme,
                    Icons.verified_user_outlined,
                    'Status',
                    'Active',
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // FORM
              InfoCard(
                title: 'Personal details',
                children: [
                  ProfileTextField(
                    controller: _nameController,
                    label: 'Full Name',
                    icon: Icons.person_outline,
                    validator: (value) {
                      if (value?.trim().isEmpty ?? true) {
                        return 'Please enter your name';
                      }
                      return null;
                    },
                    onChanged: cubit.updateName,
                  ),
                  const SizedBox(height: 16),
                  ProfileTextField(
                    controller: _emailController,
                    label: 'Email Address',
                    icon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    enabled: false,
                    helperText: 'Email cannot be changed',
                    validator: (value) {
                      if (value?.isEmpty ?? true) {
                        return 'Please enter your email';
                      }
                      return null;
                    },
                    onChanged: (value) {
                      return;
                    },
                  ),
                  const SizedBox(height: 16),
                  ProfileTextField(
                    controller: _phoneController,
                    label: 'Phone Number',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return null;
                      }

                      final cleaned = value.replaceAll(RegExp(r'[()\s\-]'), '');

                      final phoneRegex = RegExp(
                        r'^(?:\+?6?0)(?:1[0-46-9]\d{7,8}|1[1]\d{8,9}|[2-9]\d{7,8})$',
                      );

                      if (!phoneRegex.hasMatch(cleaned)) {
                        return 'Please enter a valid phone number';
                      }

                      return null;
                    },
                    onChanged: cubit.updatePhone,
                  ),
                ],
              ),

              const SizedBox(height: 32),

              // SAVE BUTTON
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: state.hasUnsavedChanges ? cubit.saveProfile : null,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    state.hasUnsavedChanges ? 'Save changes' : 'No changes yet',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(EditProfileState state) {
    const double radius = 55;
    const double diameter = radius * 2;

    // Staged image (picked but not yet saved) — show it immediately.
    if (state.imageBytes != null) {
      return ClipOval(
        child: SizedBox.square(
          dimension: diameter,
          child: Image.memory(state.imageBytes!, fit: BoxFit.cover),
        ),
      );
    }
    if (state.imageFile != null) {
      return ClipOval(
        child: SizedBox.square(
          dimension: diameter,
          child: Image.file(state.imageFile!, fit: BoxFit.cover),
        ),
      );
    }

    // Saved avatar URL — the cache-busted ?v= param ensures the network
    // image reloads after an upload without manual cache eviction.
    final avatarUrl = state.originalUser?.profileLink;
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      return ClipOval(
        child: SizedBox.square(
          dimension: diameter,
          child: Image.network(
            avatarUrl,
            key: ValueKey(avatarUrl), // rebuild widget when URL changes
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.person, size: 48),
          ),
        ),
      );
    }

    return const Icon(Icons.person, size: 48);
  }
}

Widget _infoRow(ThemeData theme, IconData icon, String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            Text(value, style: theme.textTheme.bodyMedium),
          ],
        ),
      ],
    ),
  );
}
