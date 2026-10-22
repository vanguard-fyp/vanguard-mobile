import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

/// "Incident near you" banner on Home.
///
/// Listens to [IncidentFeedCubit], finds the nearest unresolved local
/// incident within [proximityRadiusMeters] of [position], and shows it as a
/// white card: hazard artwork with a live pulse, how far away it is, and a
/// tap-through to the incident. Dismissing hides that incident only, so a
/// different incident nearby still shows.
class ProximityWarningBanner extends StatefulWidget {
  const ProximityWarningBanner({
    super.key,
    required this.position,
    this.proximityRadiusMeters = 5000,
  });

  final Position? position;
  final double proximityRadiusMeters;

  @override
  State<ProximityWarningBanner> createState() => _ProximityWarningBannerState();
}

class _ProximityWarningBannerState extends State<ProximityWarningBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  final _dismissed = <String>{};

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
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
      if (lat == null || lng == null || _dismissed.contains(inc.id)) continue;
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

  @override
  Widget build(BuildContext context) {
    if (widget.position == null) return const SizedBox.shrink();

    return BlocBuilder<IncidentFeedCubit, IncidentFeedState>(
      buildWhen: (prev, curr) => prev.localIncidents != curr.localIncidents,
      builder: (context, state) {
        final nearest = _nearest(state.localIncidents);
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          alignment: Alignment.topCenter,
          child: nearest == null
              ? const SizedBox(width: double.infinity)
              : NearbyIncidentCard(
                  incident: nearest.incident,
                  distanceMeters: nearest.distance,
                  pulse: _pulse,
                  onOpen: () {
                    HapticFeedback.selectionClick();
                    context.push('/incidents/${nearest.incident.id}');
                  },
                  onDismiss: () {
                    HapticFeedback.lightImpact();
                    setState(() => _dismissed.add(nearest.incident.id));
                  },
                ),
        );
      },
    );
  }
}

/// The banner card itself (public so it can be previewed on its own).
class NearbyIncidentCard extends StatelessWidget {
  const NearbyIncidentCard({
    super.key,
    required this.incident,
    required this.distanceMeters,
    required this.pulse,
    required this.onOpen,
    required this.onDismiss,
  });

  final LocalIncident incident;
  final double distanceMeters;
  final Animation<double> pulse;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  static IconData _icon(String type) => switch (type.toLowerCase().trim()) {
    'flood' => Icons.water_rounded,
    'flash flood' => Icons.flood_rounded,
    'landslide' => Icons.terrain_rounded,
    'severe storm' => Icons.thunderstorm_rounded,
    'forest fire' => Icons.local_fire_department_rounded,
    'haze' => Icons.blur_on_rounded,
    _ => Icons.warning_amber_rounded,
  };

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final km = distanceMeters / 1000;
    final distance = km < 1
        ? '${(distanceMeters / 10).round() * 10} m'
        : '${km.toStringAsFixed(1)} km';
    final type = incident.type.isEmpty ? 'An incident' : incident.type;
    final sev = incident.severity.toLowerCase();
    final urgent = sev == 'critical' || sev == 'high';
    final place = incident.location.split(',').first.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
            child: Row(
              children: [
                // Hazard artwork with a live "happening now" pulse.
                SizedBox.square(
                  dimension: 60,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: HazardArt(
                          hazard: incident.type,
                          icon: _icon(incident.type),
                          iconSize: 24,
                        ),
                      ),
                      Positioned(
                        top: -3,
                        right: -3,
                        child: AnimatedBuilder(
                          animation: pulse,
                          builder: (context, _) {
                            final t = pulse.value;
                            return SizedBox.square(
                              dimension: 16,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 8 + 8 * t,
                                    height: 8 + 8 * t,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.urgencyRed.withValues(
                                        alpha: 0.35 * (1 - t),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: AppColors.urgencyRed,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: palette.surface,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Near you',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                          color: urgent
                              ? AppColors.criticalBrick
                              : palette.discIcon,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$type $distance away',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (place.isNotEmpty) place,
                          _ago(incident.timestamp),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap for details',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.discIcon,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: onDismiss,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: palette.inkSoft,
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
