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

/// Full-screen Emergency SOS Alert Hub shown while panic mode is active.
///
/// Automatically opens the OS share dialog with pre-packaged emergency details
/// upon entering, without cluttering the screen with raw coordinate numbers or
/// redundant manual share buttons.
class PanicOverlay extends StatefulWidget {
  const PanicOverlay({super.key});

  @override
  State<PanicOverlay> createState() => _PanicOverlayState();
}

class _PanicOverlayState extends State<PanicOverlay> {
  bool _locating = true;
  Position? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initiateSosShare());
  }

  Future<void> _initiateSosShare() async {
    Position? position;
    try {
      position = await _getCurrentLocation();
    } catch (_) {
      position = null;
    }

    HapticFeedback.vibrate();

    if (mounted) {
      setState(() {
        _position = position;
        _locating = false;
      });
    }

    // Automatically pop up the share dialog to alert contacts via WhatsApp/SMS/Socials
    try {
      await SharePlus.instance.share(ShareParams(text: _sosMessage(position)));
    } catch (_) {
      // Ignored if dismissed by user
    }
  }

  String _sosMessage(Position? position) {
    final buffer = StringBuffer()
      ..writeln('🚨 EMERGENCY SOS ALERT — VANGUARD')
      ..writeln('I am in an emergency situation and require immediate assistance.');
    if (position != null) {
      buffer
        ..writeln()
        ..writeln('📍 Live Location:')
        ..writeln('https://maps.google.com/?q=${position.latitude},${position.longitude}');
    }
    buffer
      ..writeln()
      ..writeln('Sent via Vanguard Disaster Management');
    return buffer.toString();
  }

  Future<void> _reShare() async {
    HapticFeedback.selectionClick();
    try {
      await SharePlus.instance.share(ShareParams(text: _sosMessage(_position)));
    } catch (_) {}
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

  Future<void> _sendSms(String number) async {
    final sanitized = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final msg = Uri.encodeComponent(_sosMessage(_position));
    final uri = Uri.parse('sms:$sanitized?body=$msg');
    final ok = await launchUrl(uri);
    if (!ok && mounted) {
      _reShare();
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
      label: 'Emergency SOS Alert Hub',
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
            'Emergency SOS Hub',
            style: TextStyle(
              color: palette.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.share_rounded, size: 20),
              tooltip: 'Share SOS Again',
              onPressed: _reShare,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        // ── Top Status Card ──
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            vertical: 20,
                            horizontal: 16,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                            ),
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
                              _StatusPulse(
                                locating: _locating,
                                elderMode: elderMode,
                              ),
                              SizedBox(height: elderMode ? 16 : 12),
                              Text(
                                _locating
                                    ? 'Acquiring GPS Signal…'
                                    : 'Emergency SOS Alert Active',
                                style: GoogleFonts.inter(
                                  color: palette.ink,
                                  fontSize: elderMode ? 24 : 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _locating
                                    ? 'Packaging your emergency distress alert…'
                                    : 'Emergency share opened. You can call or message your emergency contacts directly below.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: palette.inkSoft,
                                  fontSize: elderMode ? 15 : 13,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ── Emergency Contacts Panel ──
                        _ContactsPanel(
                          contacts: contacts,
                          onCall: _call,
                          onSms: _sendSms,
                          elderMode: elderMode,
                        ),
                        const SizedBox(height: 12),

                        // ── National Hotlines Panel ──
                        _NationalHotlinesPanel(
                          onCall: _call,
                          elderMode: elderMode,
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Sticky "I'm safe" button ──
                FilledButton.icon(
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
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 52),
                    padding: EdgeInsets.symmetric(
                      vertical: elderMode ? 18 : 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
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

/// The pulsing indicator shown at the top of the SOS surface.
class _StatusPulse extends StatelessWidget {
  const _StatusPulse({required this.locating, required this.elderMode});

  final bool locating;
  final bool elderMode;

  @override
  Widget build(BuildContext context) {
    final size = elderMode ? 90.0 : 76.0;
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
            width: size * 0.72,
            height: size * 0.72,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFEF4444),
            ),
            child: locating
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    Icons.notifications_active_rounded,
                    color: Colors.white,
                    size: elderMode ? 32 : 26,
                  ),
          ),
        ],
      ),
    );
  }
}

/// The "Alert Emergency Contacts" panel with call & SMS actions.
class _ContactsPanel extends StatelessWidget {
  const _ContactsPanel({
    required this.contacts,
    required this.onCall,
    required this.onSms,
    required this.elderMode,
  });

  final List<EmergencyContact> contacts;
  final ValueChanged<String> onCall;
  final ValueChanged<String> onSms;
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
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'Designated Emergency Contacts',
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
            ],
          ),
          const SizedBox(height: 12),

          if (contacts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No emergency contacts configured.\nAdd contacts in Profile → Emergency Contacts.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.inkSoft,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < contacts.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: palette.border),
                  _ContactRow(
                    contact: contacts[i],
                    onCall: onCall,
                    onSms: onSms,
                    elderMode: elderMode,
                    palette: palette,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.contact,
    required this.onCall,
    required this.onSms,
    required this.elderMode,
    required this.palette,
  });

  final EmergencyContact contact;
  final ValueChanged<String> onCall;
  final ValueChanged<String> onSms;
  final bool elderMode;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final initial = contact.name.trim().isEmpty
        ? '?'
        : contact.name.trim()[0].toUpperCase();

    return Padding(
      padding: EdgeInsets.symmetric(vertical: elderMode ? 14 : 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: elderMode ? 24 : 20,
            backgroundColor: palette.accentSoft,
            foregroundColor: palette.accent,
            child: Text(
              initial,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: elderMode ? 18 : 15,
              ),
            ),
          ),
          SizedBox(width: elderMode ? 14 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  contact.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: elderMode ? 16 : 14,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${contact.relationship} · ${contact.phoneNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.inkSoft,
                    fontSize: elderMode ? 13 : 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Send SMS SOS',
            onPressed: () {
              HapticFeedback.selectionClick();
              onSms(contact.phoneNumber);
            },
            icon: const Icon(Icons.sms_rounded, color: Color(0xFF2563EB), size: 20),
          ),
          IconButton(
            tooltip: 'Call Emergency Contact',
            onPressed: () {
              HapticFeedback.selectionClick();
              onCall(contact.phoneNumber);
            },
            icon: const Icon(Icons.call_rounded, color: Color(0xFF16A34A), size: 20),
          ),
        ],
      ),
    );
  }
}

// ─── National hotlines quick-dial row ────────────────────────────────────────

class _NationalHotlinesPanel extends StatelessWidget {
  const _NationalHotlinesPanel({required this.onCall, required this.elderMode});

  final ValueChanged<String> onCall;
  final bool elderMode;

  static const _hotlines = [
    (name: 'MERS 999', number: '999', color: Color(0xFF3B82F6)),
    (name: 'Bomba 994', number: '994', color: Color(0xFFEF4444)),
    (name: 'APM 991', number: '991', color: Color(0xFFF59E0B)),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'National Emergency Hotlines',
            style: GoogleFonts.inter(
              fontSize: elderMode ? 15 : 13,
              fontWeight: FontWeight.w800,
              color: palette.inkSoft,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < _hotlines.length; i++) ...[
                Expanded(
                  child: _HotlineButton(
                    hotline: _hotlines[i],
                    onCall: onCall,
                    elderMode: elderMode,
                  ),
                ),
                if (i < _hotlines.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _HotlineButton extends StatelessWidget {
  const _HotlineButton({
    required this.hotline,
    required this.onCall,
    required this.elderMode,
  });

  final ({String name, String number, Color color}) hotline;
  final ValueChanged<String> onCall;
  final bool elderMode;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: hotline.color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticFeedback.selectionClick();
          onCall(hotline.number);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.call_rounded,
                color: hotline.color,
                size: elderMode ? 22 : 18,
              ),
              const SizedBox(height: 4),
              Text(
                hotline.number,
                style: TextStyle(
                  fontSize: elderMode ? 16 : 13,
                  fontWeight: FontWeight.w800,
                  color: hotline.color,
                ),
              ),
              Text(
                hotline.name.replaceAll(hotline.number, '').trim(),
                style: TextStyle(
                  fontSize: elderMode ? 11 : 10,
                  color: hotline.color.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
