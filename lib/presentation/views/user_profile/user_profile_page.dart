import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/core/sos_shortcut.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/edge_ai/edge_ai_cubit.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/theme/theme_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/profile_qr.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/views/user_home/medical_info_page.dart';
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
    context.watch<ThemeCubit>();
    final palette = HomePalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget body;
    if (userState.isLoading ||
        (userState.user == null && userState.error == null)) {
      body = const Center(child: CircularProgressIndicator());
    } else if (userState.error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Could not load your profile. ${userState.error}',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.inkSoft),
          ),
        ),
      );
    } else {
      final user = userState.user!;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 500),
            tween: Tween(begin: 0, end: 1),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - value)),
                child: child,
              ),
            ),
            child: _ProfileHeader(
              name: user.displayNameOrEmail,
              email: user.email,
              photoUrl: user.profileLink,
              place: _placeName,
              onQr: () => showProfileQR(context, user),
            ),
          ),
          const SizedBox(height: 14),

          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Shortcut(
                  icon: Icons.contact_phone_rounded,
                  label: 'Emergency\ncontacts',
                  onTap: () => context.push('/emergency-contact'),
                ),
                const SizedBox(width: 10),
                _Shortcut(
                  icon: Icons.medical_information_rounded,
                  label: 'Medical\nID',
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(builder: (_) => const MedicalInfoPage()),
                  ),
                ),
                const SizedBox(width: 10),
                _Shortcut(
                  icon: Icons.menu_book_rounded,
                  label: 'Safety\ntips',
                  onTap: () => context.push('/guide'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          const _GroupLabel('Account'),
          _Group(
            children: [
              _Row(
                icon: Icons.person_rounded,
                title: 'Edit profile',
                subtitle: 'Name, photo and phone number',
                onTap: () => context.push('/edit-profile'),
              ),
              _Row(
                icon: Icons.lock_rounded,
                title: 'Change password',
                onTap: () => context.push('/change-password'),
              ),
              _Row(
                icon: Icons.verified_user_rounded,
                title: 'Two-factor authentication',
                subtitle: 'An extra step when you sign in',
                onTap: () => context.push('/two-fa'),
              ),
            ],
          ),
          const SizedBox(height: 22),

          if (SosShortcut.hasPowerPress) ...[
            const _GroupLabel(
              'Emergency shortcuts'
            ),
            const _Group(children: [_PowerPressRow(), _SosTileRow()]),
            const SizedBox(height: 22),
          ],

          const _GroupLabel('Alerts'),
          _Group(
            children: [
              _Row(
                icon: Icons.notifications_rounded,
                title: 'Notifications',
                subtitle: 'Alerts for hazards near you',
                trailing: Switch(
                  value: _notificationsEnabled,
                  onChanged: _handleNotificationToggle,
                ),
              ),
              _Row(
                icon: Icons.place_rounded,
                title: _placeName != null && _placeName!.isNotEmpty
                    ? _placeName!
                    : 'Set my location',
                subtitle: 'Used for nearby alerts. Tap to refresh.',
                onTap: _updatingLocation ? null : _updateMyLocation,
                trailing: _updatingLocation
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.discIcon,
                        ),
                      )
                    : Icon(Icons.refresh_rounded, color: palette.discIcon),
              ),
            ],
          ),
          const SizedBox(height: 22),

          const _GroupLabel('Works offline'),
          const _Group(children: [_FloodSensorRow(), _OfflineAiRow()]),
          const SizedBox(height: 26),

          FilledButton.icon(
            onPressed: logout,
            icon: const Icon(Icons.logout_rounded, size: 20),
            label: const Text(
              'Log out',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.criticalBrick.withValues(alpha: 0.12),
              foregroundColor: AppColors.criticalBrick,
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Profile',
          style: TextStyle(
            color: palette.ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _ThemeSwitch(
              dark: isDark,
              onChanged: (dark) => context.read<ThemeCubit>().setThemeMode(
                dark ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.place,
    required this.onQr,
  });

  final String name;
  final String email;
  final String? photoUrl;
  final String? place;
  final VoidCallback onQr;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette.hero,
        ),
      ),
      child: Row(
        children: [
          Hero(
            tag: 'profile-qr',
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.25),
              ),
              child: CircleAvatar(
                key: ValueKey(photoUrl),
                radius: 34,
                backgroundColor: palette.disc,
                backgroundImage: photoUrl != null
                    ? NetworkImage(
                        '$photoUrl?t=${DateTime.now().millisecondsSinceEpoch}',
                      )
                    : null,
                child: photoUrl == null
                    ? Icon(
                        Icons.person_rounded,
                        size: 36,
                        color: palette.discIcon,
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 13,
                  ),
                ),
                if (place != null && place!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.place_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            place!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.white.withValues(alpha: 0.15),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onQr,
              child: const SizedBox.square(
                dimension: 44,
                child: Icon(
                  Icons.qr_code_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Expanded(
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: palette.disc,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 21, color: palette.discIcon),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {this.note});

  final String text;

  /// One short line under the label, when the group needs it.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(
              note!,
              style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
            ),
          ],
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: palette.border,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: palette.disc,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: palette.discIcon),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: palette.inkSoft),
                    ),
                  ],
                ],
              ),
            ),
            trailing ??
                Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
          ],
        ),
      ),
    );
  }
}

/// Turns on hearing nearby flood sensors; the readings themselves are on Home.
class _FloodSensorRow extends StatelessWidget {
  const _FloodSensorRow();

  static String _subtitle(FloodSensorPhase phase) => switch (phase) {
    FloodSensorPhase.off => 'Flood alarm with no internet',
    FloodSensorPhase.starting => 'Starting...',
    FloodSensorPhase.listening => 'Listening while the app is open',
    FloodSensorPhase.bluetoothOff => 'Turn on Bluetooth to hear sensors',
    FloodSensorPhase.permissionDenied => 'Tap to allow Nearby devices',
    FloodSensorPhase.unsupported => 'This phone has no Bluetooth LE',
    FloodSensorPhase.failed => 'Could not start. Try again.',
  };

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FloodSensorCubit, FloodSensorState>(
      builder: (context, state) {
        final cubit = context.read<FloodSensorCubit>();
        final on = switch (state.phase) {
          FloodSensorPhase.starting ||
          FloodSensorPhase.listening ||
          FloodSensorPhase.bluetoothOff => true,
          _ => false,
        };
        return _Row(
          icon: Icons.sensors_rounded,
          title: 'Flood sensors',
          subtitle: _subtitle(state.phase),
          onTap: state.phase == FloodSensorPhase.permissionDenied
              ? openAppSettings
              : null,
          trailing: Switch(
            value: on,
            onChanged: state.phase == FloodSensorPhase.unsupported
                ? null
                : (value) => value ? cubit.enable() : cubit.disable(),
          ),
        );
      },
    );
  }
}

/// Opt-in: pressing power 3 times, about 1 a second, starts the SOS countdown.
class _PowerPressRow extends StatefulWidget {
  const _PowerPressRow();

  @override
  State<_PowerPressRow> createState() => _PowerPressRowState();
}

class _PowerPressRowState extends State<_PowerPressRow> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    SosShortcut.powerPressOn().then((on) {
      if (mounted) setState(() => _on = on);
    });
  }

  Future<void> _toggle(bool value) async {
    // The SOS alert is a notification, so it needs that permission.
    if (value) await Permission.notification.request();
    final on = await SosShortcut.setPowerPress(value);
    if (!mounted) return;
    setState(() => _on = on);
    final messenger = ScaffoldMessenger.of(context);
    if (value && !on) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not turn on power button SOS.')),
      );
      return;
    }
    // Without this the alert stays a silent banner on the lock screen.
    if (on && !await SosShortcut.canOpenOverLock()) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: const Text(
            'Allow Vanguard to show alerts over the lock screen, '
            'so the SOS opens straight away.',
          ),
          action: SnackBarAction(
            label: 'Allow',
            onPressed: SosShortcut.openOverLockSettings,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Row(
      icon: Icons.power_settings_new_rounded,
      title: 'Power button SOS',
      subtitle:
          'Press power 3 times, about 1 a second. Too fast opens the camera.',
      trailing: Switch(
        value: _on ?? false,
        onChanged: _on == null ? null : _toggle,
      ),
    );
  }
}

/// Adds "Vanguard SOS" to the Quick Settings panel.
class _SosTileRow extends StatelessWidget {
  const _SosTileRow();

  @override
  Widget build(BuildContext context) {
    return _Row(
      icon: Icons.dashboard_customize_rounded,
      title: 'SOS in Quick Settings',
      subtitle: 'Swipe down from the top and tap Vanguard SOS',
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        final result = await SosShortcut.addTile();
        final text = switch (result) {
          'added' => 'Vanguard SOS is in Quick Settings.',
          'declined' => 'Not added.',
          _ => 'Swipe down twice, tap the pencil, and drag Vanguard SOS in.',
        };
        messenger.showSnackBar(SnackBar(content: Text(text)));
      },
    );
  }
}

/// The optional offline AI pack: nothing downloads until the user asks.
class _OfflineAiRow extends StatelessWidget {
  const _OfflineAiRow();

  static String get _packSize =>
      '${(EdgeAiService.packSizeMb / 1000).toStringAsFixed(1)} GB';

  static String _subtitle(EdgeAiState s) {
    if (s.phase == EdgeAiPhase.checking) return 'Checking this phone...';
    if (!s.isCapable && !s.hasAnyInstalled) {
      return s.support?.reason ?? 'Needs a 64-bit phone with 6 GB RAM';
    }
    if (s.isRemoving) return 'Removing...';
    if (s.isPreparing) {
      return s.phase == EdgeAiPhase.indexing
          ? 'Setting up... ${s.overallProgress}%'
          : 'Downloading ${s.overallProgress}% · Wi-Fi only';
    }
    if (s.error != null) return s.error!;
    if (s.isReady) return 'Installed · $_packSize · works without internet';
    if (s.optedIn && s.waitingForWifi) return 'Waiting for Wi-Fi to download';
    return 'Optional $_packSize download · Wi-Fi only';
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<EdgeAiCubit, EdgeAiState>(
      builder: (context, s) {
        final cubit = context.read<EdgeAiCubit>();
        final palette = HomePalette.of(context);

        Widget? trailing;
        if (s.isRemoving || s.phase == EdgeAiPhase.checking) {
          trailing = SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: palette.discIcon,
            ),
          );
        } else if (s.isPreparing || (s.optedIn && !s.isReady)) {
          trailing = TextButton(
            onPressed: () async {
              if (await _confirm(
                context,
                title: 'Cancel the download?',
                body:
                    'What was downloaded so far is deleted to free space. '
                    'You can download the pack again later.',
                action: 'Cancel download',
              )) {
                await cubit.cancel();
              }
            },
            child: const Text('Cancel'),
          );
        } else if (s.hasAnyInstalled) {
          trailing = TextButton(
            onPressed: () async {
              if (await _confirm(
                context,
                title: 'Remove offline AI?',
                body:
                    'Frees about $_packSize. AI Assist and the safety guide '
                    'search will need internet again.',
                action: 'Remove',
              )) {
                await cubit.remove();
              }
            },
            child: const Text('Remove'),
          );
        } else if (s.isCapable) {
          trailing = FilledButton.tonal(
            onPressed: () async {
              if (await _confirm(
                context,
                title: 'Download offline AI?',
                body:
                    'About $_packSize. It downloads on Wi-Fi only and lets '
                    'AI Assist answer and search the safety guide with no '
                    'internet. You can remove it any time here.',
                action: 'Download',
              )) {
                await cubit.download();
              }
            },
            child: const Text('Download'),
          );
        } else {
          trailing = const SizedBox.shrink();
        }

        return _Row(
          icon: Icons.offline_bolt_rounded,
          title: 'Offline AI pack',
          subtitle: _subtitle(s),
          trailing: trailing,
        );
      },
    );
  }
}

class _ThemeSwitch extends StatelessWidget {
  const _ThemeSwitch({required this.dark, required this.onChanged});

  final bool dark;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    Widget side(bool isDarkSide, IconData icon, String label) {
      final active = dark == isDarkSide;
      return Semantics(
        button: true,
        selected: active,
        label: label,
        child: GestureDetector(
          onTap: () => onChanged(isDarkSide),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 32,
            decoration: BoxDecoration(
              color: active ? palette.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              icon,
              size: 18,
              color: active ? Colors.white : palette.inkSoft,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          side(false, Icons.light_mode_rounded, 'Light mode'),
          side(true, Icons.dark_mode_rounded, 'Dark mode'),
        ],
      ),
    );
  }
}
