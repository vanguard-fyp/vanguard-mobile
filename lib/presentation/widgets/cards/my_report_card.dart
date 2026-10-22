import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

/// A compact card summarising one of the user's own submitted reports:
/// photo (or hazard artwork), reference + status, title, severity and age.
/// White card in the app palette; status and severity use the shared tints.
class MyReportCard extends StatelessWidget {
  const MyReportCard({super.key, required this.report, this.onTap});

  final LocalIncident report;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final status = report.status.isEmpty ? 'Pending' : report.status;
    final imageUrl = report.mediaUrls.isNotEmpty
        ? report.mediaUrls.first.trim()
        : '';
    final art = HazardArt(
      hazard: report.type,
      icon: _icon(report.type),
      iconSize: 24,
    );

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
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 64,
                  child: imageUrl.startsWith('http')
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => art,
                        )
                      : art,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            report.displayId.isEmpty
                                ? 'Report'
                                : report.displayId,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.inkSoft,
                            ),
                          ),
                        ),
                        _Pill(
                          label: status,
                          tint: _statusTint(context, status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      report.title.isEmpty ? 'Untitled report' : report.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Pill(
                          label: report.severity.isEmpty
                              ? 'Info'
                              : report.severity,
                          tint: _severityTint(context, report.severity),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: palette.inkSoft,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _timeAgo(report.timestamp),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

AppTint _statusTint(BuildContext context, String status) {
  final palette = HomePalette.of(context);
  return switch (status.toLowerCase().trim()) {
    'resolved' => AppTint.of(context, AppTone.aid),
    'responding' => AppTint(palette.primary, Colors.white),
    'rejected' => AppTint(palette.surfaceAlt, palette.inkSoft),
    _ => AppTint(palette.disc, palette.discIcon),
  };
}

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

IconData _icon(String type) => switch (type.toLowerCase().trim()) {
  'flood' => Icons.water_rounded,
  'flash flood' => Icons.flood_rounded,
  'landslide' => Icons.terrain_rounded,
  'severe storm' => Icons.thunderstorm_rounded,
  'forest fire' => Icons.local_fire_department_rounded,
  'haze' => Icons.blur_on_rounded,
  _ => Icons.report_problem_rounded,
};

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.tint});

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

String _timeAgo(DateTime ts) {
  final diff = DateTime.now().difference(ts);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
