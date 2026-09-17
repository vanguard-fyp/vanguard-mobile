import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';

/// A horizontally scrolling section of incidents reported near the user.
///
/// Shows up to five active/pending incidents. When the user's position is
/// known, cards are ordered by proximity and display a distance; otherwise
/// they fall back to newest-first with distance hidden.
class NearbyIncidentsSection extends StatelessWidget {
  const NearbyIncidentsSection({
    super.key,
    required this.incidents,
    this.userPosition,
  });

  final List<LocalIncident> incidents;
  final Position? userPosition;

  static const _maxItems = 5;

  List<LocalIncident> _visibleIncidents() {
    final active = incidents.where((i) {
      final s = i.status.toLowerCase().trim();
      return s == 'active' || s == 'pending';
    }).toList();

    final pos = userPosition;
    if (pos != null) {
      active.sort((a, b) {
        final da = _distanceMetres(pos, a) ?? double.infinity;
        final db = _distanceMetres(pos, b) ?? double.infinity;
        return da.compareTo(db);
      });
    } else {
      active.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    }
    return active.take(_maxItems).toList();
  }

  static double? _distanceMetres(Position pos, LocalIncident i) {
    if (i.lat == null || i.lng == null) return null;
    return Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      i.lat!,
      i.lng!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleIncidents();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(title: 'Nearby Incidents'),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          const _EmptyState(message: 'No incidents reported near you.')
        else
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              itemCount: visible.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final incident = visible[index];
                final metres = userPosition == null
                    ? null
                    : _distanceMetres(userPosition!, incident);
                return _IncidentCard(
                  incident: incident,
                  distanceMetres: metres,
                );
              },
            ),
          ),
      ],
    );
  }
}

// ─── Incident card ──────────────────────────────────────────────────────────

class _IncidentCard extends StatelessWidget {
  const _IncidentCard({required this.incident, required this.distanceMetres});

  final LocalIncident incident;
  final double? distanceMetres;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = severityColor(context, incident.severity);

    return GestureDetector(
      onTap: () => context.push('/incidents/${incident.id}'),
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: cs.onSurface.withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _incidentIcon(incident.type),
                    color: accent,
                    size: 20,
                  ),
                ),
                const Spacer(),
                _SeverityBadge(label: incident.severity, accent: accent),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              incident.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: cs.onSurface,
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 13,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  _timeAgo(incident.timestamp),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                if (distanceMetres != null) ...[
                  const Spacer(),
                  Icon(
                    Icons.near_me_rounded,
                    size: 13,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _distanceLabel(distanceMetres!),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared bits ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

class _SeverityBadge extends StatelessWidget {
  const _SeverityBadge({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final display = label.trim().isEmpty ? 'Info' : label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        display,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: cs.onSurfaceVariant,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ────────────────────────────────────────────────────────────────

IconData _incidentIcon(String type) {
  switch (type.toLowerCase().trim()) {
    case 'flood':
      return Icons.water_rounded;
    case 'flash flood':
      return Icons.flood_rounded;
    case 'landslide':
      return Icons.terrain_rounded;
    case 'severe storm':
      return Icons.thunderstorm_rounded;
    case 'forest fire':
      return Icons.local_fire_department_rounded;
    case 'earthquake':
      return Icons.landscape_rounded;
    case 'tsunami':
      return Icons.waves_rounded;
    case 'tropical cyclone':
      return Icons.cyclone_rounded;
    default:
      return Icons.report_problem_rounded;
  }
}

String _distanceLabel(double metres) {
  final km = metres / 1000;
  if (km < 1) return '${metres.round()} m';
  return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
}

String _timeAgo(DateTime ts) {
  final diff = DateTime.now().difference(ts);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
