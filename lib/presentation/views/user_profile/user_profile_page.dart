
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/theme/theme_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/profile_qr.dart';
import 'package:vanguard_mobile/presentation/widgets/tiles/section_tile.dart';
import 'package:vanguard_mobile/presentation/widgets/tiles/settings_tile.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _notificationsEnabled = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthCubit>().state.user;
    _nameController.text = user?.displayName ?? '';
    _emailController.text = user?.email ?? '';
    _checkNotificationPermission();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _checkNotificationPermission() async {
    final status = await Permission.notification.status;
    if (mounted) {
      setState(() {
        _notificationsEnabled = status.isGranted;
      });
    }
  }

  Future<void> _handleNotificationToggle(bool value) async {
    if (value) {
      // Request permission
      final status = await Permission.notification.request();

      if (status.isGranted) {
        if (mounted) {
          setState(() => _notificationsEnabled = true);
          showCustomSnackbar(context, "Notification enabled", isError: false);
        }
      } else if (status.isPermanentlyDenied) {
        // User has permanently denied permission, open settings
        if (mounted) {
          _showPermissionDialog();
        }
      } else {
        if (mounted) {
          _showPermissionDialog();
        }
      }
    } else {
      if (mounted) {
        _showPermissionDialog();
      }
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notification Settings'),
        content: const Text(
          'To change notification permissions, please go to your device settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: Text(
              'Open Settings',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  void logout() async {
    try {
      await context.read<AuthCubit>().logout();
      if (mounted) {
        showCustomSnackbar(context, "Logged out successfully", isError: false);
        context.go('/login');
      }
    } catch (e) {
      if (mounted) showCustomSnackbar(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userState = context.watch<AuthCubit>().state;
    final themeMode = context.watch<ThemeCubit>().state;
    final theme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          "Profile",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(
              themeMode == ThemeMode.dark ? Icons.light_mode : Icons.dark_mode,
            ),
            onPressed: () => context.read<ThemeCubit>().toggle(),
          ),
        ],
      ),
      body: userState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : userState.error != null
          ? Center(child: Text('Error: ${userState.error}'))
          : Builder(builder: (context) {
              final user = userState.user;
              if (user == null) {
                return const Center(child: CircularProgressIndicator());
              }

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              20 + kToolbarHeight + MediaQuery.of(context).padding.top,
              20,
              20,
            ),
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 600),
                  tween: Tween(begin: 0, end: 1),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) {
                    return Opacity(
                      opacity: value,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - value)),
                        child: child,
                      ),
                    );
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Hero(
                        tag: 'profile-qr',
                        child: CircleAvatar(
                          key: ValueKey(user.profileLink),
                          radius: 40,
                          backgroundImage: user.profileLink != null
                              ? NetworkImage(
                                  '${user.profileLink}?t=${DateTime.now().millisecondsSinceEpoch}',
                                )
                              // ? NetworkImage(user.profileLink ?? '')
                              : null,
                          child: user.profileLink == null
                              ? const Icon(Icons.person, size: 40)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 18),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.displayNameOrEmail,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user.email,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                            const SizedBox(height: 8),

                            // Status badge
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                "Active",
                                style: TextStyle(
                                  color: theme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // QR Button
                      IconButton(
                        tooltip: "Show QR",
                        icon: const Icon(Icons.qr_code_rounded, size: 28),
                        onPressed: () => showProfileQR(context, user),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),

                SectionTile(title: "Account"),
                SettingsTile(
                  title: "Edit Profile",
                  icon: Icons.edit,
                  onTap: () => context.push('/edit-profile'),
                ),

                SettingsTile(
                  title: "Change Password",
                  icon: Icons.lock_outline,
                  onTap: () => context.push('/change-password'),
                ),

                SectionTile(title: "Security"),
                SettingsTile(
                  title: "Two-Factor Authentication",
                  icon: Icons.security,
                  onTap: () => context.push('/two-fa'),
                ),
                SettingsTile(
                  title: "Emergency Contact",
                  icon: Icons.contact_phone,
                  onTap: () => context.push('/emergency-contact'),
                ),

                SectionTile(title: "Preferences"),
                SettingsTile(
                  title: "Enable Notifications",
                  icon: Icons.notifications_none,
                  trailing: Switch(
                    value: _notificationsEnabled,
                    onChanged: _handleNotificationToggle,
                  ),
                ),
                const SizedBox(height: 30),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: logout,
                    icon: Icon(Icons.logout, color: theme.error),
                    label: Text(
                      'Logout',
                      style: TextStyle(color: theme.error, fontSize: 15),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                        color: theme.error.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
            }),
    );
  }
}
