import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

/// A recent-incident card: the incident's photo (or the hazard's artwork, as
/// used by the safety tips) on top with its severity, then the title and the
/// location on a full-width line.
class TrendingCardShell extends StatelessWidget {
  const TrendingCardShell({
    super.key,
    required this.onTap,
    required this.icon,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.hazard = '',
    this.photoUrl,
    this.isNearby = false,
  });

  final VoidCallback onTap;
  final IconData icon;
  final String badge;
  final String title;
  final String subtitle;
  final String trailing;

  /// Hazard type, for the artwork when there is no photo.
  final String hazard;

  /// First uploaded photo (admin or citizen), when there is one.
  final String? photoUrl;

  /// When true, a small "Nearby" chip shows the incident is close to the user.
  final bool isNearby;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final art = HazardArt(hazard: hazard, icon: icon, iconSize: 30);
    final photo = photoUrl;
    return SizedBox(
      width: 232,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 82,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo != null && photo.startsWith('http'))
                      Image.network(
                        photo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => art,
                      )
                    else
                      art,
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Row(
                        children: [
                          TrendingBadge(label: badge, onImage: true),
                          if (isNearby) ...[
                            const SizedBox(width: 6),
                            const NearbyBadge(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: palette.ink,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: palette.inkSoft,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.inkSoft,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            trailing,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Neutral accent pill (severity / "Global" label).
class TrendingBadge extends StatelessWidget {
  const TrendingBadge({super.key, required this.label, this.onImage = false});

  final String label;

  /// Sits on a photo / artwork: a solid surface chip so it stays readable.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    // Only Critical / High carry colour; every other label stays light blue.
    final level = label.toLowerCase();
    final urgent = level == 'critical' || level == 'high';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onImage
            ? HomePalette.of(context).surface
            : urgent
            ? AppColors.criticalBrick.withValues(alpha: 0.12)
            : HomePalette.of(context).disc,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: urgent
              ? AppColors.criticalBrick
              : HomePalette.of(context).discIcon,
        ),
      ),
    );
  }
}

/// A caution-tone pill that flags an incident as physically close to the user.
class NearbyBadge extends StatelessWidget {
  const NearbyBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: HomePalette.of(context).hero.first,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.near_me_rounded, size: 11, color: Colors.white),
          SizedBox(width: 3),
          Text(
            'Nearby',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class TrendingSectionHeader extends StatelessWidget {
  const TrendingSectionHeader({super.key, required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Recent incidents',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        TextButton(
          onPressed: onViewAll,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'View all',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.discIcon,
            ),
          ),
        ),
      ],
    );
  }
}

class TrendingEmptyState extends StatelessWidget {
  const TrendingEmptyState({super.key, required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final success = AppSemanticColors.of(context).success;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.shield_rounded, color: success, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'No active incidents nearby',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'All local sectors report normal conditions.',
                  style: TextStyle(fontSize: 12, color: palette.inkSoft),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              onRefresh();
            },
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Refresh feed',
          ),
        ],
      ),
    );
  }
}

class TrendingErrorState extends StatelessWidget {
  const TrendingErrorState({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final critical = Theme.of(context).colorScheme.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: critical.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: critical.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.cloud_off_rounded, color: critical, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Could not load incidents',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Check connection and tap retry.',
                  style: TextStyle(fontSize: 12, color: palette.inkSoft),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: () {
              HapticFeedback.selectionClick();
              onRetry();
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
            ),
            child: const Text(
              'Retry',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact relative-time label ("now", "5m", "2h", "3d").
String trendingTimeAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  return '${diff.inDays}d';
}
