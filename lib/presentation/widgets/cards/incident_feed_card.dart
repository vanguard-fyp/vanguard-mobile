import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/skeleton_box.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// A single card in the merged incident feed.
///
/// Pattern-matches on the sealed [IncidentFeedItem] union. White card, a
/// photo (or the hazard's navy artwork) on the left, title + place/time, and
/// one level pill. Only urgent levels carry colour, so the list stays calm.
class IncidentFeedCard extends StatelessWidget {
  const IncidentFeedCard({super.key, required this.item, this.onTap});

  final IncidentFeedItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    final String? imageUrl;
    final IconData icon;
    final String hazard;
    final String title;
    final String type;
    final String meta;
    final String levelLabel;
    final AppTint levelTint;
    var ongoing = false;

    switch (item) {
      case LocalFeedItem(:final incident):
        imageUrl = incident.mediaUrls.isNotEmpty
            ? incident.mediaUrls.first
            : null;
        icon = _incidentIcon(incident.type);
        hazard = incident.type;
        title = incident.title.isEmpty ? 'Incident' : incident.title;
        type = incident.type.isEmpty ? 'Local report' : incident.type;
        meta = _metaLine(
          location: incident.location.isEmpty
              ? null
              : incident.location.split(',').first,
          time: _timeAgo(incident.timestamp),
        );
        levelLabel = _localLevelLabel(incident.severity);
        levelTint = _severityTint(context, incident.severity);
      case GlobalFeedItem(:final event):
        // GDACS images are small map symbols; the hazard artwork reads better.
        imageUrl = null;
        icon = event.eventIcon;
        ongoing = event.isCurrent ?? false;
        hazard = event.hazardName;
        title = event.title;
        type = event.hazardName;
        final countries = event.affectedCountries?.trim();
        meta = _metaLine(
          location: (countries?.isNotEmpty ?? false) ? countries : null,
          time: DateFormat('d MMM yyyy').format(event.date.myr),
        );
        levelLabel = _alertLabel(event.alertLevel);
        levelTint = _alertTint(context, event.alertLevel);
    }

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
          child: Row(
            children: [
              _Thumbnail(imageUrl: imageUrl, icon: icon, hazard: hazard),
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
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.isEmpty ? type : '$type · $meta',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: palette.inkSoft),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _LevelPill(label: levelLabel, tint: levelTint),
                        if (ongoing) ...[
                          const SizedBox(width: 6),
                          _LevelPill(
                            label: 'Ongoing',
                            tint: AppTint(palette.disc, palette.discIcon),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: palette.inkSoft,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Critical / High in brick, everything else light blue.
AppTint _severityTint(BuildContext context, String severity) {
  final s = severity.toLowerCase().trim();
  if (s == 'critical' || s == 'high') {
    return AppTint(
      AppColors.criticalBrick.withValues(alpha: 0.12),
      AppColors.criticalBrick,
    );
  }
  final palette = HomePalette.of(context);
  return AppTint(palette.disc, palette.discIcon);
}

/// GDACS colours mapped onto the app's tones.
AppTint _alertTint(BuildContext context, String? level) => switch (level
    ?.toLowerCase()
    .trim()) {
  'red' => AppTint(
    AppColors.criticalBrick.withValues(alpha: 0.12),
    AppColors.criticalBrick,
  ),
  'orange' => AppTint.of(context, AppTone.caution),
  'green' => AppTint.of(context, AppTone.aid),
  _ => AppTint(HomePalette.of(context).disc, HomePalette.of(context).discIcon),
};

// ─── Thumbnail (photo with skeleton placeholder, or hazard artwork) ──────────

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.imageUrl,
    required this.icon,
    required this.hazard,
  });

  final String? imageUrl;
  final IconData icon;
  final String hazard;

  @override
  Widget build(BuildContext context) {
    const size = 64.0;
    final art = HazardArt(hazard: hazard, icon: icon, iconSize: 24);
    final url = imageUrl?.trim() ?? '';

    final Widget child;
    if (url.isEmpty) {
      child = art;
    } else if (url.startsWith('http://') || url.startsWith('https://')) {
      child = Image.network(
        url,
        fit: BoxFit.cover,
        loadingBuilder: (context, img, progress) => progress == null
            ? img
            : const SkeletonShimmer(
                child: SkeletonBox(width: size, height: size, radius: 14),
              ),
        errorBuilder: (_, _, _) => art,
      );
    } else {
      child = Image.file(
        File(url),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => art,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(dimension: size, child: child),
    );
  }
}

// ─── Level pill ──────────────────────────────────────────────────────────────

class _LevelPill extends StatelessWidget {
  const _LevelPill({required this.label, required this.tint});

  final String label;
  final AppTint tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: tint.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: tint.ink,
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
