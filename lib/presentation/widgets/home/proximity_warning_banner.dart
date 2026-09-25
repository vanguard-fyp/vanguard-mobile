import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';

/// A light-hearted, cartoon-style "be careful" nudge that appears temporarily
/// when the user is physically close to a reported incident.
///
/// It listens to [IncidentFeedCubit] via [BlocBuilder], finds the nearest local
/// incident within [proximityRadiusMeters] of [position], and gently bobs a
/// friendly warning mascot with guidance. The banner auto-dismisses after a
/// short while and can be tapped to dismiss early. It uses the semantic warning
/// tone (not the red SOS palette) so it reads as a caution, not alarm.
class ProximityWarningBanner extends StatefulWidget {
  const ProximityWarningBanner({
    super.key,
    required this.position,
    this.proximityRadiusMeters = 5000,
    this.visibleFor = const Duration(seconds: 8),
  });

  final Position? position;
  final double proximityRadiusMeters;
  final Duration visibleFor;

  @override
  State<ProximityWarningBanner> createState() => _ProximityWarningBannerState();
}

class _ProximityWarningBannerState extends State<ProximityWarningBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob;
  Timer? _dismissTimer;
  bool _dismissed = false;
  String? _shownIncidentId;

  @override
  void initState() {
    super.initState();
    _bob = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _bob.dispose();
    _dismissTimer?.cancel();
    super.dispose();
  }

  ({LocalIncident incident, double distance})? _nearest(
    List<LocalIncident> incidents,
  ) {
    final pos = widget.position;
    if (pos == null) return null;
    ({LocalIncident incident, double distance})? best;
    for (final inc in incidents) {
      final lat = inc.lat;
      final lng = inc.lng;
      if (lat == null || lng == null) continue;
      final status = inc.status.toLowerCase();
      if (status == 'resolved' || status == 'rejected') continue;
      final dist = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        lat,
        lng,
      );
      if (dist <= widget.proximityRadiusMeters &&
          (best == null || dist < best.distance)) {
        best = (incident: inc, distance: dist);
      }
    }
    return best;
  }

  /// Arms the auto-dismiss timer the first time a given incident becomes the
  /// nearest one. Safe to call repeatedly; it only re-arms on a new incident.
  void _armAutoDismissFor(String incidentId) {
    if (_shownIncidentId == incidentId && !_dismissed) return;
    _shownIncidentId = incidentId;
    _dismissed = false;
    _dismissTimer?.cancel();
    _dismissTimer = Timer(widget.visibleFor, () {
      if (mounted) setState(() => _dismissed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.position == null) return const SizedBox.shrink();

    return BlocBuilder<IncidentFeedCubit, IncidentFeedState>(
      buildWhen: (prev, curr) => prev.localIncidents != curr.localIncidents,
      builder: (context, state) {
        final nearest = _nearest(state.localIncidents);
        if (nearest == null || _dismissed) return const SizedBox.shrink();

      
        // TODO: Check which UX is better
        // _armAutoDismissFor(nearest.incident.id);
        if (_dismissed) return const SizedBox.shrink();

        return _WarningCard(
          incident: nearest.incident,
          distanceMeters: nearest.distance,
          bob: _bob,
          onDismiss: () {
            if (mounted) setState(() => _dismissed = true);
          },
        );
      },
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({
    required this.incident,
    required this.distanceMeters,
    required this.bob,
    required this.onDismiss,
  });

  final LocalIncident incident;
  final double distanceMeters;
  final Animation<double> bob;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final warning = AppSemanticColors.of(context);
    final palette = HomePalette.of(context);
    final km = distanceMeters / 1000;
    final distanceLabel = km < 1
        ? '${distanceMeters.round()} m away'
        : '${km.toStringAsFixed(1)} km away';

    return GestureDetector(
      onTap: onDismiss,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        decoration: BoxDecoration(
          color: warning.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: warning.warning.withValues(alpha: 0.4),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            AnimatedBuilder(
              animation: bob,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, -4 * bob.value),
                child: Transform.rotate(
                  angle: -0.08 + 0.16 * bob.value,
                  child: child,
                ),
              ),
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: warning.warning.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/images/cartoons/meow-cute.png',
                  fit: BoxFit.cover,
                  height: 20,
                  errorBuilder: (context, error, stack) => Icon(
                    Icons.sentiment_very_dissatisfied_rounded,
                    color: warning.warning,
                    size: 28,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Heads up — stay careful!',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('⚠️', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'A ${incident.type.toLowerCase()} incident is $distanceLabel. '
                    'Keep alert and avoid the area if you can.',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: palette.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.close_rounded, size: 18, color: palette.inkSoft),
          ],
        ),
      ),
    );
  }
}
