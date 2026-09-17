import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/incident_feed_item.dart';
import 'package:vanguard_mobile/data/model/local_incident.dart';

/// A single card in the merged incident feed.
///
/// Pattern-matches on the sealed [IncidentFeedItem] union:
/// - [LocalFeedItem] renders the citizen/authority incident with its
///   `ai_priority_score` band badge and a `Local` source chip.
/// - [GlobalFeedItem] renders a GDACS event with its `alertLevel` badge and a
///   `GDACS` source chip.
///
/// All colours come from theme tokens or the severity/alert-level helpers —
/// there are no hardcoded palette values.
class IncidentFeedCard extends StatelessWidget {
  const IncidentFeedCard({super.key, required this.item, this.onTap});

  final IncidentFeedItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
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
          padding: const EdgeInsets.all(14),
          child: switch (item) {
            LocalFeedItem(:final incident) => _LocalBody(incident: incident),
            GlobalFeedItem(:final event) => _GlobalBody(event: event),
          },
        ),
      ),
    );
  }
}

// ─── Local incident body ─────────────────────────────────────────────────────

class _LocalBody extends StatelessWidget {
  const _LocalBody({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = severityColor(context, incident.severity);
    final score = incident.aiPriorityScore;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_incidentIcon(incident.type), color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    incident.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    incident.type.isEmpty ? 'Incident' : incident.type,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (score != null) _PriorityBadge(score: score),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SourceChip(label: 'Local', icon: Icons.place_rounded),
            _Pill(
              label: incident.severity.isEmpty ? 'Info' : incident.severity,
              color: accent,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              Icons.location_on_rounded,
              size: 14,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                incident.location.isEmpty ? 'Unknown location' : incident.location,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.schedule_rounded, size: 14, color: cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              _timeAgo(incident.timestamp),
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Global (GDACS) body ─────────────────────────────────────────────────────

class _GlobalBody extends StatelessWidget {
  const _GlobalBody({required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = alertLevelColor(context, event.alertLevel);
    final countries = event.affectedCountries?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(event.eventIcon, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    event.eventType ?? 'Global alert',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SourceChip(label: 'GDACS', icon: Icons.public_rounded),
            _Pill(
              label: _alertLabel(event.alertLevel),
              color: accent,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (countries != null && countries.isNotEmpty) ...[
              Icon(Icons.flag_rounded, size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  countries,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ] else
              const Spacer(),
            const SizedBox(width: 8),
            Icon(
              Icons.calendar_today_rounded,
              size: 13,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              DateFormat('d MMM yyyy').format(event.date),
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Shared bits ─────────────────────────────────────────────────────────────

/// Numeric AI-priority badge, coloured by score band.
class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final color = _scoreColor(context, score);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$score',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              height: 1,
              color: color,
            ),
          ),
          Text(
            'AI',
            style: GoogleFonts.inter(
              fontSize: 8,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: color.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: cs.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

/// Colour band for an AI priority score (0–100): green ≤ 40, amber 41–70,
/// red > 70. Reuses the semantic tokens so it stays theme-consistent.
Color _scoreColor(BuildContext context, int score) {
  final cs = Theme.of(context).colorScheme;
  final sem = AppSemanticColors.of(context);
  if (score > 70) return cs.error;
  if (score > 40) return sem.warning;
  return sem.success;
}

String _alertLabel(String? level) {
  if (level == null || level.trim().isEmpty) return 'Alert';
  final l = level.trim();
  return '${l[0].toUpperCase()}${l.substring(1).toLowerCase()} alert';
}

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

String _timeAgo(DateTime ts) {
  final diff = DateTime.now().difference(ts);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
