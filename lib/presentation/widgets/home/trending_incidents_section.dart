import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/model/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/incident_feed_item.dart';
import 'package:vanguard_mobile/data/model/local_incident.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_palette.dart';

/// "Trending Incidents" — the highest-priority events happening now.
class TrendingIncidentsSection extends StatelessWidget {
  const TrendingIncidentsSection({super.key, this.pagePadding = 16});

  final double pagePadding;

  static const _maxItems = 6;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<IncidentFeedCubit, IncidentFeedState>(
      builder: (context, state) {
        final items = state.mergedFeed.take(_maxItems).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pagePadding),
              child: _SectionHeader(onViewAll: () => context.go('/search')),
            ),
            const SizedBox(height: 12),
            SizedBox(height: 156, child: _body(context, state, items)),
          ],
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    IncidentFeedState state,
    List<IncidentFeedItem> items,
  ) {
    if (state.isLoading && items.isEmpty) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.only(left: pagePadding),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, _) => const _SkeletonIncidentCard(),
      );
    }
    if (state.localError != null && items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pagePadding),
        child: _ErrorState(
          onRetry: () => context.read<IncidentFeedCubit>().loadFeed(null),
        ),
      );
    }
    if (items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pagePadding),
        child: _EmptyState(
          onRefresh: () => context.read<IncidentFeedCubit>().loadFeed(null),
        ),
      );
    }

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.only(left: pagePadding),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        return switch (item) {
          LocalFeedItem(:final incident) => _LocalCard(incident: incident),
          GlobalFeedItem(:final event) => _GlobalCard(event: event),
        };
      },
    );
  }
}

// ─── Local incident card ─────────────────────────────────────────────────────

class _LocalCard extends StatelessWidget {
  const _LocalCard({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      onTap: () {
        HapticFeedback.selectionClick();
        context.push('/incidents/${incident.id}');
      },
      icon: _iconFor(incident.type),
      badge: incident.severity,
      title: incident.title,
      subtitle: incident.location,
      trailing: _timeAgo(incident.timestamp),
    );
  }

  IconData _iconFor(String type) {
    switch (type.toLowerCase()) {
      case 'flood':
      case 'flash flood':
        return Icons.water_rounded;
      case 'landslide':
        return Icons.terrain_rounded;
      case 'forest fire':
        return Icons.local_fire_department_rounded;
      case 'earthquake':
        return Icons.public_rounded;
      case 'tsunami':
        return Icons.waves_rounded;
      default:
        return Icons.warning_amber_rounded;
    }
  }
}

// ─── Global (GDACS) card ─────────────────────────────────────────────────────

class _GlobalCard extends StatelessWidget {
  const _GlobalCard({required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      onTap: () {
        HapticFeedback.selectionClick();
        context.push('/gdacs/${event.eventId ?? ''}', extra: event);
      },
      icon: event.eventIcon,
      badge: 'Global',
      title: event.title,
      subtitle: event.affectedCountries ?? 'Global alert',
      trailing: _timeAgo(event.date),
    );
  }
}

// ─── Shared card shell ───────────────────────────────────────────────────────

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.onTap,
    required this.icon,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final VoidCallback onTap;
  final IconData icon;
  final String badge;
  final String title;
  final String subtitle;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return SizedBox(
      width: 240,
      child: Material(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: palette.accent, size: 20),
                    ),
                    const Spacer(),
                    _Badge(label: badge),
                  ],
                ),
                const SizedBox(height: 10),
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
                      Icons.location_on_rounded,
                      size: 13,
                      color: palette.inkSoft,
                    ),
                    const SizedBox(width: 4),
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
      ),
    );
  }
}

class _SkeletonIncidentCard extends StatefulWidget {
  const _SkeletonIncidentCard();

  @override
  State<_SkeletonIncidentCard> createState() => _SkeletonIncidentCardState();
}

class _SkeletonIncidentCardState extends State<_SkeletonIncidentCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = 0.35 + (_controller.value * 0.4);
        return Opacity(
          opacity: opacity,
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
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 50,
                      height: 20,
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: 170,
                  height: 14,
                  decoration: BoxDecoration(
                    color: palette.accentSoft,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 110,
                  height: 14,
                  decoration: BoxDecoration(
                    color: palette.accentSoft,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Container(
                      width: 90,
                      height: 12,
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 30,
                      height: 12,
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: palette.accent,
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Recent Incidents',
          style: TextStyle(
            fontSize: 18,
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
              color: palette.accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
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
              color: const Color(0xFF22C55E).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.shield_rounded, color: Color(0xFF16A34A), size: 24),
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

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.cloud_off_rounded, color: Color(0xFFDC2626), size: 24),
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
            child: const Text('Retry', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

String _timeAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  return '${diff.inDays}d';
}
