import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

/// Progress of one thing the SOS does for the user.
enum _Step { pending, working, done, failed }

/// Full-screen Emergency SOS shown while panic mode is active.
///
/// After a short cancellable countdown it does the work for the user instead
/// of handing them buttons: it raises a real assistance request (with GPS) to
/// the response team, opens one prefilled text to every emergency contact,
/// and then tracks the request's status. "I'm safe" closes the loop: the
/// request is cancelled and the same contacts get an all-clear text.
class PanicOverlay extends StatefulWidget {
  const PanicOverlay({super.key});

  @override
  State<PanicOverlay> createState() => _PanicOverlayState();
}

class _PanicOverlayState extends State<PanicOverlay> {
  static const _countdownFrom = 5;
  static const _pollEvery = Duration(seconds: 20);

  final _service = IncidentService();
  Timer? _ticker;
  Timer? _statusPoll;
  late final Future<void> _locating;

  /// The in-flight (or finished) responders request, so "I'm safe" can wait
  /// for its SOS number instead of missing a request still being created.
  Future<void>? _alerting;

  int _secondsLeft = _countdownFrom;
  bool _sent = false;
  bool _ending = false;

  _Step _locationStep = _Step.working;
  Position? _position;
  String? _placeName;

  _Step _respondersStep = _Step.pending;

  /// Retries reuse this, so they never file a second SOS.
  final String _requestId = const Uuid().v4();

  /// A flood sensor has the SOS, but nothing has confirmed officers do.
  bool _heldBySensor = false;
  String? _reference;
  String _requestStatus = 'Pending';

  _Step _contactsStep = _Step.pending;

  @override
  void initState() {
    super.initState();
    // Locate during the countdown so the alert is ready the moment it fires.
    _locating = _locate();
    HapticFeedback.heavyImpact();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsLeft <= 1) {
        _send();
      } else {
        HapticFeedback.selectionClick();
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _statusPoll?.cancel();
    super.dispose();
  }

  // ── Location ────────────────────────────────────────────────────────────

  Future<void> _locate() async {
    Position? position;
    try {
      position = await _getCurrentLocation().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      try {
        position = await Geolocator.getLastKnownPosition();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _position = position;
      _locationStep = position == null ? _Step.failed : _Step.done;
    });
    if (position == null) return;
    try {
      final marks = await Geocoding()
          .placemarkFromCoordinates(position.latitude, position.longitude)
          .timeout(const Duration(seconds: 5));
      if (marks.isNotEmpty && mounted) {
        final p = marks.first;
        final parts = <String>{
          if ((p.subLocality ?? '').isNotEmpty) p.subLocality!,
          if ((p.locality ?? '').isNotEmpty) p.locality!,
          if ((p.administrativeArea ?? '').isNotEmpty) p.administrativeArea!,
        };
        if (parts.isNotEmpty) setState(() => _placeName = parts.join(', '));
      }
    } catch (_) {}
  }

  // ── Sending ─────────────────────────────────────────────────────────────

  Future<void> _send() async {
    if (_sent) return;
    _ticker?.cancel();
    HapticFeedback.vibrate();
    setState(() => _sent = true);
    await _locating;
    if (!mounted) return;
    _alerting = _alertResponders();
    await _textContacts();
  }

  String _reporterContact() {
    final user = context.read<AuthCubit>().state.user;
    final phone = user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return user?.email ?? 'anonymous';
  }

  Future<void> _alertResponders() async {
    final position = _position;
    if (position == null) {
      setState(() => _respondersStep = _Step.failed);
      return;
    }
    setState(() {
      _respondersStep = _Step.working;
      _heldBySensor = false;
    });
    final payload = <String, dynamic>{
      'request_type': 'Rescue',
      'description':
          'SOS from the Vanguard app: this person pressed the emergency '
          'button and needs help now.',
      'location':
          _placeName ??
          '${position.latitude.toStringAsFixed(5)}, '
              '${position.longitude.toStringAsFixed(5)}',
      'lat': position.latitude,
      'lng': position.longitude,
      'people_affected': 1,
      'media_urls': const <String>[],
      'reporter_contact': _reporterContact(),
      'client_request_id': _requestId,
    };
    try {
      final receipt = await _service.createAssistanceRequest(payload);
      if (!mounted) return;
      setState(() {
        _reference = receipt.reference;
        _respondersStep = _Step.done;
      });
      _statusPoll = Timer.periodic(_pollEvery, (_) => _refreshStatus());
    } catch (_) {
      if (mounted) await _alertThroughSensor(payload);
    }
  }

  /// No connection to the backend: a flood sensor nearby may still have one.
  Future<void> _alertThroughSensor(Map<String, dynamic> payload) async {
    final relay = context.read<SosRelayCubit>();
    final stage = await relay.relay(payload);
    if (!mounted) return;
    setState(() {
      if (stage == SosRelayStage.delivered) {
        _reference = relay.state.reference;
        _respondersStep = _Step.done;
      } else {
        _heldBySensor = stage == SosRelayStage.sentToSensor;
        _respondersStep = _Step.failed;
      }
    });
  }

  /// Retry from the status card: re-locate if needed, then send again.
  Future<void> _retryResponders() async {
    HapticFeedback.selectionClick();
    if (_position == null) {
      setState(() => _locationStep = _Step.working);
      await _locate();
      if (!mounted) return;
    }
    _alerting = _alertResponders();
    await _alerting;
  }

  Future<void> _refreshStatus() async {
    final reference = _reference;
    if (reference == null) return;
    final mine = await _service.fetchMyAssistanceRequests(_reporterContact());
    for (final r in mine) {
      if (r.displayId == reference || r.id == reference) {
        if (mounted && r.status != _requestStatus) {
          HapticFeedback.mediumImpact();
          setState(() => _requestStatus = r.status);
        }
        return;
      }
    }
  }

  List<EmergencyContact> get _contacts =>
      context.read<EmergencyContactsCubit>().state.contacts;

  String _sosMessage() {
    final position = _position;
    final buffer = StringBuffer()
      ..writeln('🚨 EMERGENCY SOS — VANGUARD')
      ..writeln('I am in an emergency and need help now.');
    if (position != null) {
      buffer
        ..writeln()
        ..writeln(
          '📍 My location${_placeName == null ? '' : ' ($_placeName)'}:',
        )
        ..writeln(
          'https://maps.google.com/?q=${position.latitude},${position.longitude}',
        );
    }
    buffer
      ..writeln()
      ..writeln('Sent via Vanguard Disaster Management');
    return buffer.toString();
  }

  static const _safeMessage =
      "✅ I'm safe now. Please ignore my earlier SOS alert.\n\n"
      'Sent via Vanguard Disaster Management';

  /// Opens the SMS app once with every emergency contact as a recipient and
  /// the message filled in, so a single tap on Send reaches everyone.
  Future<bool> _smsAll(String body) async {
    final numbers = _contacts
        .map((c) => c.phoneNumber.replaceAll(RegExp(r'[^0-9+]'), ''))
        .where((n) => n.isNotEmpty)
        .toList();
    if (numbers.isEmpty) return false;
    final uri = Uri.parse(
      'sms:${numbers.join(',')}?body=${Uri.encodeComponent(body)}',
    );
    try {
      if (await launchUrl(uri)) return true;
    } catch (_) {}
    try {
      await SharePlus.instance.share(ShareParams(text: body));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _textContacts() async {
    if (_contacts.isEmpty) {
      setState(() => _contactsStep = _Step.failed);
      return;
    }
    setState(() => _contactsStep = _Step.working);
    final ok = await _smsAll(_sosMessage());
    if (mounted) {
      setState(() => _contactsStep = ok ? _Step.done : _Step.failed);
    }
  }

  Future<void> _shareElsewhere() async {
    HapticFeedback.selectionClick();
    try {
      await SharePlus.instance.share(ShareParams(text: _sosMessage()));
    } catch (_) {}
  }

  // ── Ending ──────────────────────────────────────────────────────────────

  void _end() {
    if (!mounted) return;
    context.read<HomeCubit>().setPanicMode(false);
  }

  void _cancelCountdown() {
    HapticFeedback.lightImpact();
    _ticker?.cancel();
    _end();
  }

  Future<void> _imSafe() async {
    if (_ending) return;
    final confirmed = await _showSafeSheet(
      context,
      requestPending:
          _respondersStep == _Step.working || _respondersStep == _Step.done,
      reference: _reference,
      textContacts: _contactsStep == _Step.done,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _ending = true);
    HapticFeedback.mediumImpact();

    // Let a request that is still being created finish, so it is cancelled
    // rather than left open on the dashboard.
    try {
      await _alerting?.timeout(const Duration(seconds: 15));
    } catch (_) {}
    if (!mounted) return;

    final reference = _reference;
    if (reference != null) {
      try {
        await _service.updateAssistanceStatus(reference, 'Cancelled');
      } catch (_) {
        // Stay on the SOS: closing would leave responders heading out.
        if (!mounted) return;
        setState(() => _ending = false);
        showCustomSnackbar(
          context,
          'Could not cancel $reference. Check your connection and try '
          'again, or call 999 if responders are on the way.',
          isError: true,
        );
        return;
      }
    }
    _statusPoll?.cancel();
    if (_contactsStep == _Step.done) await _smsAll(_safeMessage);
    _end();
  }

  void _onBack() => _sent ? _imSafe() : _cancelCountdown();

  // ── Calls ───────────────────────────────────────────────────────────────

  Future<void> _call(String number) async {
    final sanitized = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri.parse('tel:$sanitized'));
    if (!ok && mounted) {
      showCustomSnackbar(
        context,
        'Could not start a call to $number.',
        isError: true,
      );
    }
  }

  // ── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>((c) => c.state.elderMode);
    final contacts = context
        .select<EmergencyContactsCubit, List<EmergencyContact>>(
          (c) => c.state.contacts,
        );
    final palette = HomePalette.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Semantics(
        label: 'Emergency SOS active',
        liveRegion: true,
        child: Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(
            backgroundColor: palette.background,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              onPressed: _onBack,
              icon: Icon(Icons.chevron_left, color: palette.ink),
              tooltip: _sent ? 'End SOS' : 'Cancel SOS',
            ),
            title: Text(
              'Emergency SOS',
              style: TextStyle(
                color: palette.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  children: [
                    if (!_sent)
                      _CountdownCard(
                        secondsLeft: _secondsLeft,
                        total: _countdownFrom,
                        contactCount: contacts.length,
                        elderMode: elderMode,
                        onSendNow: _send,
                      )
                    else
                      _ProgressCard(
                        elderMode: elderMode,
                        locationStep: _locationStep,
                        placeName: _placeName,
                        respondersStep: _respondersStep,
                        heldBySensor: _heldBySensor,
                        reference: _reference,
                        requestStatus: _requestStatus,
                        contactsStep: _contactsStep,
                        contacts: contacts,
                        onRetryResponders: _retryResponders,
                        onTextAgain: _textContacts,
                        onAddContacts: () =>
                            context.push('/emergency-contacts'),
                        onShareElsewhere: _shareElsewhere,
                      ),
                    const SizedBox(height: 22),
                    _SectionLabel('Call for help', elderMode: elderMode),
                    const SizedBox(height: 10),
                    _HotlineButtons(onCall: _call, elderMode: elderMode),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: _sent
                      ? _SafeButton(
                          elderMode: elderMode,
                          busy: _ending,
                          onPressed: _imSafe,
                        )
                      : OutlinedButton(
                          onPressed: _cancelCountdown,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.discIcon,
                            side: BorderSide(color: palette.discIcon),
                            minimumSize: Size(
                              double.infinity,
                              elderMode ? 58 : 52,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            "Cancel — don't send",
                            style: TextStyle(
                              fontSize: elderMode ? 17 : 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
              ),
            ],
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.elderMode});

  final String text;
  final bool elderMode;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: elderMode ? 18 : 16,
        fontWeight: FontWeight.w700,
        color: HomePalette.of(context).ink,
      ),
    );
  }
}

/// Navy hero card shared by both phases.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: HomePalette.of(context).hero,
        ),
      ),
      child: child,
    );
  }
}

/// Phase 1: what is about to happen, with a visible countdown and the
/// option to skip the wait.
class _CountdownCard extends StatelessWidget {
  const _CountdownCard({
    required this.secondsLeft,
    required this.total,
    required this.contactCount,
    required this.elderMode,
    required this.onSendNow,
  });

  final int secondsLeft;
  final int total;
  final int contactCount;
  final bool elderMode;
  final VoidCallback onSendNow;

  @override
  Widget build(BuildContext context) {
    final big = elderMode;
    final soft = Colors.white.withValues(alpha: 0.8);
    final ringSize = big ? 84.0 : 76.0;
    return _HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: ringSize,
                height: ringSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: (secondsLeft - 1) / total),
                        duration: const Duration(seconds: 1),
                        builder: (_, v, _) => CircularProgressIndicator(
                          value: v,
                          strokeWidth: 5,
                          color: AppColors.urgencyRed,
                          backgroundColor: Colors.white.withValues(alpha: 0.15),
                        ),
                      ),
                    ),
                    Text(
                      '$secondsLeft',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: big ? 34 : 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Sending SOS in $secondsLeft…',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: big ? 23 : 20,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Bullet(
            icon: Icons.support_agent_rounded,
            text: 'Alert the response team with your location',
            big: big,
            color: soft,
          ),
          const SizedBox(height: 8),
          _Bullet(
            icon: Icons.sms_rounded,
            text: contactCount == 0
                ? 'No emergency contacts saved to text'
                : 'Text your $contactCount emergency '
                      '${contactCount == 1 ? 'contact' : 'contacts'} in one go',
            big: big,
            color: soft,
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onSendNow,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: HomePalette.of(context).hero.first,
              minimumSize: Size(double.infinity, big ? 56 : 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              'Send now',
              style: TextStyle(
                fontSize: big ? 17 : 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({
    required this.icon,
    required this.text,
    required this.big,
    required this.color,
  });

  final IconData icon;
  final String text;
  final bool big;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: big ? 20 : 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: color, fontSize: big ? 15.5 : 14),
          ),
        ),
      ],
    );
  }
}

/// Phase 2: a checklist of what the SOS has already done, with the live
/// request status as the headline.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.elderMode,
    required this.locationStep,
    required this.placeName,
    required this.respondersStep,
    required this.heldBySensor,
    required this.reference,
    required this.requestStatus,
    required this.contactsStep,
    required this.contacts,
    required this.onRetryResponders,
    required this.onTextAgain,
    required this.onAddContacts,
    required this.onShareElsewhere,
  });

  final bool elderMode;
  final _Step locationStep;
  final String? placeName;
  final _Step respondersStep;
  final bool heldBySensor;
  final String? reference;
  final String requestStatus;
  final _Step contactsStep;
  final List<EmergencyContact> contacts;
  final VoidCallback onRetryResponders;
  final VoidCallback onTextAgain;
  final VoidCallback onAddContacts;
  final VoidCallback onShareElsewhere;

  (String, String) get _headline => switch (respondersStep) {
    _Step.pending ||
    _Step.working => ('Sending your SOS…', 'Stay where you are if it is safe.'),
    _Step.failed => (
      'Responders not reached',
      'Call 999 now, then try again below.',
    ),
    _Step.done => switch (requestStatus) {
      'Acknowledged' => (
        'Your SOS has been seen',
        'The response team is arranging help.',
      ),
      'Dispatched' => (
        'Help is on the way',
        'Stay where you are if it is safe.',
      ),
      'Resolved' => ('Marked resolved', 'The response team closed your SOS.'),
      'Cancelled' => ('SOS cancelled', 'Your request is no longer active.'),
      _ => ('SOS sent', 'Waiting for a responder to pick it up.'),
    },
  };

  @override
  Widget build(BuildContext context) {
    final big = elderMode;
    final (title, subtitle) = _headline;
    final names = contacts
        .map((c) => c.name.trim().split(' ').first)
        .where((n) => n.isNotEmpty)
        .toList();
    final who = names.length <= 3
        ? names.join(', ')
        : '${names.take(2).join(', ')} +${names.length - 2}';

    return _HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: Colors.white,
              fontSize: big ? 24 : 21,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: big ? 15 : 13.5,
            ),
          ),
          const SizedBox(height: 16),
          _StatusRow(
            step: locationStep,
            big: big,
            text: switch (locationStep) {
              _Step.done =>
                placeName == null ? 'Location found' : 'Location · $placeName',
              _Step.failed => 'Location unavailable',
              _ => 'Finding your location…',
            },
          ),
          _StatusRow(
            step: respondersStep,
            big: big,
            text: switch (respondersStep) {
              _Step.done => 'Response team alerted · $reference',
              _Step.failed =>
                heldBySensor
                    ? 'Sent to a flood sensor, not yet confirmed by officers'
                    : locationStep == _Step.failed
                    ? 'Needs your location to alert responders'
                    : 'Could not reach the response team',
              _ => 'Alerting the response team…',
            },
            actionLabel: respondersStep == _Step.failed ? 'Retry' : null,
            onAction: onRetryResponders,
          ),
          _StatusRow(
            step: contacts.isEmpty ? _Step.failed : contactsStep,
            big: big,
            text: contacts.isEmpty
                ? 'No emergency contacts saved'
                : switch (contactsStep) {
                    _Step.done => 'Text ready for $who — tap Send',
                    _Step.failed => 'Could not open Messages',
                    _ => 'Preparing text for $who…',
                  },
            actionLabel: contacts.isEmpty
                ? 'Add'
                : contactsStep == _Step.working
                ? null
                : 'Text again',
            onAction: contacts.isEmpty ? onAddContacts : onTextAgain,
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: onShareElsewhere,
            icon: const Icon(Icons.ios_share_rounded, size: 18),
            label: const Text('Share via WhatsApp or other apps'),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white.withValues(alpha: 0.85),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.step,
    required this.text,
    required this.big,
    this.actionLabel,
    this.onAction,
  });

  final _Step step;
  final String text;
  final bool big;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final icon = switch (step) {
      _Step.working || _Step.pending => const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      ),
      _Step.done => const Icon(
        Icons.check_rounded,
        size: 16,
        color: Colors.white,
      ),
      _Step.failed => const Icon(
        Icons.priority_high_rounded,
        size: 16,
        color: Colors.white,
      ),
    };
    final discColor = switch (step) {
      _Step.done => AppColors.successGreen,
      _Step.failed => AppColors.urgencyRed,
      _ => Colors.white.withValues(alpha: 0.15),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: discColor, shape: BoxShape.circle),
            child: icon,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: Colors.white,
                fontSize: big ? 15.5 : 14,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: const StadiumBorder(),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 999 is the one big action; Bomba and Civil Defence stay one tap away.
class _HotlineButtons extends StatefulWidget {
  const _HotlineButtons({required this.onCall, required this.elderMode});

  final ValueChanged<String> onCall;
  final bool elderMode;

  @override
  State<_HotlineButtons> createState() => _HotlineButtonsState();
}

class _HotlineButtonsState extends State<_HotlineButtons> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final elderMode = widget.elderMode;
    Widget line(String number, String label) => Expanded(
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onCall(number);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.disc,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.call_rounded,
                    size: 18,
                    color: palette.discIcon,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        number,
                        style: TextStyle(
                          fontSize: elderMode ? 18 : 16,
                          fontWeight: FontWeight.w800,
                          color: palette.ink,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: elderMode ? 13 : 12,
                          color: palette.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () {
            HapticFeedback.heavyImpact();
            widget.onCall('999');
          },
          icon: const Icon(Icons.call_rounded),
          label: Text(
            'Call 999 · Police & Ambulance',
            style: TextStyle(
              fontSize: elderMode ? 18 : 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.urgencyRed,
            foregroundColor: Colors.white,
            minimumSize: Size(double.infinity, elderMode ? 62 : 56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _more
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      line('994', 'Bomba'),
                      const SizedBox(width: 10),
                      line('991', 'Civil Defence'),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        Center(
          child: TextButton.icon(
            onPressed: () => setState(() => _more = !_more),
            icon: Icon(
              _more ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 18,
            ),
            label: Text(_more ? 'Fewer lines' : 'More emergency lines'),
            style: TextButton.styleFrom(foregroundColor: palette.discIcon),
          ),
        ),
      ],
    );
  }
}

/// The closing action: green, because it means the danger is over.
class _SafeButton extends StatelessWidget {
  const _SafeButton({
    required this.elderMode,
    required this.busy,
    required this.onPressed,
  });

  final bool elderMode;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tint = AppTint.of(context, AppTone.aid);
    return FilledButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: tint.ink),
            )
          : const Icon(Icons.check_circle_outline_rounded),
      label: Text(
        "I'm safe now",
        style: TextStyle(
          fontSize: elderMode ? 17 : 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      style: FilledButton.styleFrom(
        foregroundColor: tint.ink,
        backgroundColor: tint.bg,
        disabledBackgroundColor: tint.bg,
        minimumSize: Size(double.infinity, elderMode ? 58 : 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

/// "Are you safe now?" confirmation, styled like the app's other sheets:
/// what ending the SOS will do, a green confirm and a quiet way back.
Future<bool?> _showSafeSheet(
  BuildContext context, {
  required bool requestPending,
  required String? reference,
  required bool textContacts,
}) {
  final palette = HomePalette.of(context);
  final aid = AppTint.of(context, AppTone.aid);
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: palette.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) {
      Widget effect(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.disc,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: palette.discIcon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ),
          ],
        ),
      );

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: aid.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.verified_user_rounded,
                      size: 28,
                      color: aid.ink,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    'Are you safe now?',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Only end the SOS once you are out of danger. This will:',
                style: TextStyle(fontSize: 13.5, color: palette.inkSoft),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    if (requestPending)
                      effect(
                        Icons.cancel_schedule_send_rounded,
                        reference == null
                            ? 'Cancel your SOS request with the response team'
                            : 'Cancel $reference with the response team',
                      ),
                    if (textContacts)
                      effect(
                        Icons.sms_rounded,
                        "Text your contacts that you're safe",
                      ),
                    effect(Icons.close_rounded, 'Close the SOS screen'),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text(
                  "Yes, I'm safe",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.successGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                style: TextButton.styleFrom(
                  foregroundColor: palette.discIcon,
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text(
                  'Keep SOS on',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
