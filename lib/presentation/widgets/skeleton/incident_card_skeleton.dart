import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/skeleton_box.dart';

/// Loading placeholder that mirrors the layout of [IncidentFeedCard] so the
/// first-load transition feels seamless (no layout jump when data arrives).
class IncidentCardSkeleton extends StatelessWidget {
  const IncidentCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return SkeletonShimmer(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail placeholder.
            const SkeletonBox(width: 56, height: 56, radius: 14),
            const SizedBox(width: 12),
            // Text lines.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  SkeletonBox(width: double.infinity, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 120, height: 12),
                  SizedBox(height: 14),
                  SkeletonBox(width: 160, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A vertical stack of [IncidentCardSkeleton]s for full-list first loads.
class IncidentListSkeleton extends StatelessWidget {
  const IncidentListSkeleton({super.key, this.count = 6, this.padding});

  final int count;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding ?? const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: count,
      separatorBuilder: (_, index) => const SizedBox(height: 12),
      itemBuilder: (_, index) => const IncidentCardSkeleton(),
    );
  }
}

/// Compact horizontal skeleton card used by the home "Trending" carousel.
class TrendingCardSkeleton extends StatelessWidget {
  const TrendingCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return SkeletonShimmer(
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Row(
              children: [
                SkeletonBox(width: 36, height: 36, radius: 10),
                Spacer(),
                SkeletonBox(width: 50, height: 20, radius: 6),
              ],
            ),
            SizedBox(height: 14),
            SkeletonBox(width: 170, height: 14, radius: 4),
            SizedBox(height: 8),
            SkeletonBox(width: 110, height: 14, radius: 4),
            SizedBox(height: 16),
            Row(
              children: [
                SkeletonBox(width: 90, height: 12, radius: 4),
                Spacer(),
                SkeletonBox(width: 30, height: 12, radius: 4),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
