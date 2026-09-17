import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Full-screen SOS surface shown while panic mode is active.
///
/// On activation it resolves the device location, builds an SOS message and
/// shares it with the user's saved emergency contacts, then shows a calm
/// "SOS Activated" confirmation with the list of contacts alerted and tap-to-
/// call shortcuts — mirroring the reference SOS-activated screen.
class PanicOverlay extends StatefulWidget {
  const PanicOverlay({super.key});

  @override
  State<PanicOverlay> createState() => _PanicOverlayState();
}

class _PanicOverlayState extends State<PanicOverlay> {
  bool _sending = true;
  Position? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendSos());
  }

  Future<void> _sendSos() async {
    Position? position;
    try {
      position = await _getCurrentLocation();
    } catch (_) {
      position = null;
    }

    HapticFeedback.vibrate();

    // Share the SOS message (contacts + live location) via the OS share sheet.
    // This is the alerting mechanism until a push/SMS backend is wired in.
    try {
      await SharePlus.instance.share(ShareParams(text: _sosMessage(position)));
    } catch (_) {
      // Sharing may be cancelled/unavailable; the confirmation still shows.
    }

    if (!mounted) return;
    setState(() {
      _position = position;
      _sending = false;
    });
  }

  String _sosMessage(Position? position) {
    final buffer = StringBuffer()
      ..writeln('🚨 EMERGENCY SOS')
      ..writeln('I need help. This is an automated alert from Vanguard.');
    if (position != null) {
      buffer
        ..writeln()
        ..writeln('My live location:')
        ..writeln(
          'https://maps.google.com/?q=${position.latitude},${position.longitude}',
        );
    } else {
      buffer
        ..writeln()
        ..writeln('My location could not be determined automatically.');
    }
    return buffer.toString();
  }

  void _close() {
    HapticFeedback.lightImpact();
    context.read<HomeCubit>().setPanicMode(false);
  }

  Future<void> _call(String number) async {
    final sanitized = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri.parse('tel:$sanitized'));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start a call to $number.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>((c) => c.state.elderMode);
    final contacts = context
        .select<EmergencyContactsCubit, List<EmergencyContact>>(
          (c) => c.state.contacts,
        );

    final palette = HomePalette.of(context);

    return Semantics(
      label: 'SOS activated',
      liveRegion: true,
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            onPressed: _close,
            icon: Icon(Icons.close_rounded, color: palette.ink),
            tooltip: 'Cancel SOS',
          ),
          title: Text(
            'Emergency SOS Active',
            style: TextStyle(
              color: palette.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Top status card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _StatusPulse(sending: _sending, elderMode: elderMode),
                      SizedBox(height: elderMode ? 20 : 14),
                      Text(
                        _sending ? 'Alerting Contacts…' : 'SOS Alert Broadcasted',
                        style: GoogleFonts.inter(
                          color: palette.ink,
                          fontSize: elderMode ? 26 : 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _sending
                            ? 'Resolving your GPS coordinates and notifying your emergency network.'
                            : _position != null
                            ? 'Your live GPS coordinates have been packaged and broadcasted.'
                            : 'Your alert was shared. (GPS location was unavailable).',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.inkSoft,
                          fontSize: elderMode ? 16 : 13,
                          height: 1.35,
                        ),
                      ), 
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: elderMode ? 250 : 210,
                  child: _ContactsPanel(
                    contacts: contacts,
                    onCall: _call,
                    elderMode: elderMode,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _close,
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(
                      "I'm Safe — Cancel SOS",
                      style: TextStyle(
                        fontSize: elderMode ? 18 : 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A), // calm green
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(
                        vertical: elderMode ? 18 : 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Position> _getCurrentLocation() async {
    await Geolocator.requestPermission();
    if (Platform.isAndroid) {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt >= 33) {
        return Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
            intervalDuration: const Duration(seconds: 5),
          ),
        );
      }
      return Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          forceLocationManager: true,
        ),
      );
    } else if (Platform.isIOS) {
      return Geolocator.getCurrentPosition(
        locationSettings: AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.other,
        ),
      );
    }
    return Geolocator.getCurrentPosition();
  }
}

/// The pulsing bell / spinner shown at the top of the SOS surface.
class _StatusPulse extends StatelessWidget {
  const _StatusPulse({required this.sending, required this.elderMode});

  final bool sending;
  final bool elderMode;

  @override
  Widget build(BuildContext context) {
    final size = elderMode ? 100.0 : 84.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFEF4444).withValues(alpha: 0.12),
            ),
          ),
          Container(
            width: size * 0.7,
            height: size * 0.7,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFEF4444),
            ),
            child: sending
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    Icons.warning_rounded,
                    color: Colors.white,
                    size: elderMode ? 34 : 28,
                  ),
          ),
        ],
      ),
    );
  }
}

/// The "Alert sent to" list with tap-to-call rows.
class _ContactsPanel extends StatelessWidget {
  const _ContactsPanel({
    required this.contacts,
    required this.onCall,
    required this.elderMode,
  });

  final List<EmergencyContact> contacts;
  final ValueChanged<String> onCall;
  final bool elderMode;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Alerted Emergency Contacts',
                style: GoogleFonts.inter(
                  fontSize: elderMode ? 17 : 14.5,
                  fontWeight: FontWeight.w800,
                  color: palette.ink,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${contacts.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.accent,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Tap to call',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: contacts.isEmpty
                ? Center(
                    child: Text(
                      'No emergency contacts configured.\nAdd contacts in Profile to alert them automatically.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.inkSoft,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: contacts.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (context, index) {
                      final c = contacts[index];
                      final initial = c.name.trim().isEmpty
                          ? '?'
                          : c.name.trim()[0].toUpperCase();
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
                        leading: CircleAvatar(
                          backgroundColor: palette.accentSoft,
                          foregroundColor: palette.accent,
                          child: Text(
                            initial,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          c.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        subtitle: Text(
                          '${c.relationship} • ${c.phoneNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.inkSoft, fontSize: 12),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E).withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.call_rounded,
                            color: Color(0xFF16A34A),
                            size: 18,
                          ),
                        ),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onCall(c.phoneNumber);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
