import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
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

  // Location state
  String? _placeName;
  bool _updatingLocation = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthCubit>().state.user;
    _nameController.text = user?.displayName ?? '';
    _emailController.text = user?.email ?? '';
    _checkNotificationPermission();
    _loadStoredLocation().then((_) {
      if (mounted) _updateMyLocation();
    });
  }

  Future<void> _loadStoredLocation() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _placeName = prefs.getString('last_place_name');
    });
  }

  Future<void> _updateMyLocation() async {
    if (_updatingLocation) return;
    setState(() => _updatingLocation = true);

    try {
      // Ensure permission before requesting position.
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          showCustomSnackbar(
            context,
            'Location permission denied',
            isError: true,
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );

      final lat = double.parse(position.latitude.toStringAsFixed(4));
      final lng = double.parse(position.longitude.toStringAsFixed(4));

      // Reverse geocode; on failure fall back to raw coordinates.
      String placeName;
      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final parts = <String>[];
          if (place.locality?.isNotEmpty ?? false) parts.add(place.locality!);
          if (place.country?.isNotEmpty ?? false) parts.add(place.country!);
          placeName = parts.isNotEmpty
              ? parts.join(', ')
              : '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
        } else {
          placeName = '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
        }
      } catch (_) {
        placeName = '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('last_lat', lat);
      await prefs.setDouble('last_lng', lng);
      await prefs.setString('last_place_name', placeName);

      if (!mounted) return;
      setState(() {
        _placeName = placeName;
      });

      // Refresh the LocationCubit-resolved name shown elsewhere.
      await context.read<LocationCubit>().load();
    } on TimeoutException {
      // GPS timed out — use whatever cached location we already have and
      // proceed silently. No error shown; _loadStoredLocation already set
      // _placeName from the last successful fix.
    } catch (e) {
      final msg = e.toString().toLowerCase();
      // Don't show an error for permission-denied (handled above) or
      // for location-services-disabled states — just fail silently.
      if (mounted &&
          !msg.contains('permission') &&
          !msg.contains('location service')) {
        showCustomSnackbar(
          context,
          'Could not update your location. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _updatingLocation = false);
    }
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
          : SafeArea(
            child: Builder(
                builder: (context) {
                  final user = userState.user;
                  if (user == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
            
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      10,
                      20,
                      10,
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
                                      style: TextStyle(
                                        color: theme.onSurfaceVariant,
                                      ),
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
            
                        SectionTile(title: "Location"),
                        SettingsTile(
                          //   // The tile label now reflects the resolved place name,
                          //   // falling back to a prompt when the location is unknown.
                          title: _placeName != null && _placeName!.isNotEmpty
                              ? _placeName!
                              : "Update your location",
                          icon: Icons.place_outlined,
                          onTap: _updatingLocation ? null : _updateMyLocation,
                          trailing: _updatingLocation
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh),
                        ),
            
                        // SectionTile(title: "Support & Help"),
                        // SettingsTile(
                        //   title: "Feedback & Support",
                        //   icon: Icons.support_agent_rounded,
                        //   onTap: () => context.push('/feedback-support'),
                        // ),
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
                },
              ),
          ),
    );
  }
}
