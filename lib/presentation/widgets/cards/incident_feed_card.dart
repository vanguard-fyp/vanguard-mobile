import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/skeleton_box.dart';

/// A single card in the merged incident feed.
///
/// Pattern-matches on the sealed [IncidentFeedItem] union. The design is
/// intentionally calm: one thin severity accent, a single severity pill, and a
/// compact meta line. Colour is used sparingly so the list stays scannable.
class IncidentFeedCard extends StatelessWidget {
  const IncidentFeedCard({super.key, required this.item, this.onTap});

  final IncidentFeedItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final Color accent;
    final String? imageUrl;
    final IconData icon;
    final String title;
    final String type;
    final String meta;
    final String severityLabel;

    switch (item) {
      case LocalFeedItem(:final incident):
        accent = severityColor(context, incident.severity);
        imageUrl = incident.mediaUrls.isNotEmpty
            ? incident.mediaUrls.first
            : null;
        icon = _incidentIcon(incident.type);
        title = incident.title.isEmpty ? 'Incident' : incident.title;
        type = incident.type.isEmpty ? 'Local report' : incident.type;
        meta = _metaLine(
          location: incident.location.isEmpty ? null : incident.location,
          time: _timeAgo(incident.timestamp),
        );
        severityLabel = _localLevelLabel(incident.severity);
      case GlobalFeedItem(:final event):
        accent = alertLevelColor(context, event.alertLevel);
        imageUrl = (event.imageUrl?.isNotEmpty ?? false)
            ? event.imageUrl
            : null;
        icon = event.eventIcon;
        title = event.title;
        type = event.eventType ?? 'Global alert';
        final countries = event.affectedCountries?.trim();
        meta = _metaLine(
          location: (countries?.isNotEmpty ?? false) ? countries : null,
          time: DateFormat('d MMM yyyy').format(event.date),
        );
        severityLabel = _alertLabel(event.alertLevel);
    }

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(16),
            // Uniform hairline border (a non-uniform Border with a borderRadius
            // throws at paint time, which previously blanked the whole list).
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.25),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            // The card height is driven by its content (the text column). The
            // severity accent is drawn as a left border on the padded content
            // rather than as a stretched flex child — that avoids both the
            // first-load vertical overflow (from IntrinsicHeight pinning) and
            // the collapsed/blank cards (from stretching a height-less stripe).
            child: Container(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: accent, width: 4)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _Thumbnail(imageUrl: imageUrl, icon: icon, accent: accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            meta.isEmpty ? type : '$type · $meta',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _SeverityPill(label: severityLabel, color: accent),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Thumbnail (image with skeleton placeholder, or icon fallback) ───────────

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.imageUrl,
    required this.icon,
    required this.accent,
  });

  final String? imageUrl;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    final radius = BorderRadius.circular(12);

    if (imageUrl == null || imageUrl!.trim().isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: radius,
        ),
        child: Icon(icon, color: accent, size: 24),
      );
    }

    final url = imageUrl!.trim();
    final isNetwork = url.startsWith('http://') || url.startsWith('https://');

    return ClipRRect(
      borderRadius: radius,
      child: isNetwork
          ? Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const SkeletonShimmer(
                  child: SkeletonBox(width: size, height: size, radius: 12),
                );
              },
              errorBuilder: (context, error, stack) => Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: radius,
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
            )
          : Image.file(
              File(url),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: radius,
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
            ),
    );
  }
}

// ─── Severity pill ───────────────────────────────────────────────────────────

class _SeverityPill extends StatelessWidget {
  const _SeverityPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

String _metaLine({String? location, required String time}) {
  if (location != null && location.isNotEmpty) return '$location · $time';
  return time;
}

/// Maps a local incident severity onto the national disaster escalation
/// ladder used on the web dashboard:
///   * Low / Medium → Level 1 (localised)
///   * High         → Level 2 (state)
///   * Critical     → Level 3 · National
String _localLevelLabel(String severity) {
  switch (severity.toLowerCase().trim()) {
    case 'critical':
      return 'Level 3 · National';
    case 'high':
      return 'Level 2';
    case 'medium':
      return 'Level 1';
    case 'low':
      return 'Level 1';
    default:
      return 'Advisory';
  }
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
