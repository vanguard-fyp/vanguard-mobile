import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Full offline disaster guide library.
///
/// Lists all supported disaster types. Tapping any entry opens
/// [DisasterGuideDetailPage]. Content is fully bundled — no network required.
class DisasterGuideListPage extends StatelessWidget {
  const DisasterGuideListPage({super.key});

  static const _guides = <_GuideEntry>[
    _GuideEntry(
      index: 0,
      label: 'Floods',
      subtitle: 'Move to high ground, avoid flooded roads.',
      icon: Icons.water_rounded,
      iconColor: Color(0xFF0369A1),
      bgColor: Color(0xFFE0F2FE),
      severity: 'Alert',
    ),
    _GuideEntry(
      index: 1,
      label: 'Earthquake',
      subtitle: 'Drop, cover and hold on until shaking stops.',
      icon: Icons.public_rounded,
      iconColor: Color(0xFFB45309),
      bgColor: Color(0xFFFEF3C7),
      severity: 'Danger',
    ),
    _GuideEntry(
      index: 2,
      label: 'Tsunami',
      subtitle: 'Head inland immediately and stay on high ground.',
      icon: Icons.waves_rounded,
      iconColor: Color(0xFF0891B2),
      bgColor: Color(0xFFCFFAFE),
      severity: 'Danger',
    ),
    _GuideEntry(
      index: 3,
      label: 'Fire',
      subtitle: 'Stay low under smoke and evacuate fast.',
      icon: Icons.local_fire_department_rounded,
      iconColor: Color(0xFFDC2626),
      bgColor: Color(0xFFFEE2E2),
      severity: 'Alert',
    ),
    _GuideEntry(
      index: 4,
      label: 'Volcano',
      subtitle: 'Follow evacuation routes, avoid ashfall areas.',
      icon: Icons.terrain_rounded,
      iconColor: Color(0xFFEA580C),
      bgColor: Color(0xFFFFEDD5),
      severity: 'Alert',
    ),
    _GuideEntry(
      index: 5,
      label: 'Strong Winds',
      subtitle: 'Stay indoors and secure all loose items.',
      icon: Icons.air_rounded,
      iconColor: Color(0xFF4F46E5),
      bgColor: Color(0xFFE0E7FF),
      severity: 'Alert',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text('Disaster Guide'),
        elevation: 0,
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Offline badge ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.offline_bolt_rounded,
                    size: 16,
                    color: palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All guides are available offline — no internet required.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.ink,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // ── Guide list ──
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: _guides.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final g = _guides[i];
                return _GuideCard(
                  entry: g,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    context.push(
                      '/guide-detail',
                      extra: DisasterGuideArgs(
                        icon: g.icon,
                        label: g.label,
                        index: g.index,
                      ),
                    );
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

// ─────────────────────────────────────────────

class _GuideEntry {
  const _GuideEntry({
    required this.index,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.severity,
  });

  final int index;
  final String label;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final String severity;
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.entry, required this.onTap});

  final _GuideEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBg = isDark
        ? entry.iconColor.withValues(alpha: 0.15)
        : entry.bgColor;

    // Severity chip colour
    final chipColor = entry.severity == 'Danger'
        ? const Color(0xFFDC2626)
        : const Color(0xFFF59E0B);
    final chipBg = chipColor.withValues(alpha: 0.10);

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              // Icon tile
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: resolvedBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(entry.icon, color: entry.iconColor, size: 28),
              ),
              const SizedBox(width: 14),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          entry.label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            entry.severity,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: chipColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.inkSoft,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.inkSoft,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
