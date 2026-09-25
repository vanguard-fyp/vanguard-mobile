import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/trending_incident_cards.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/incident_card_skeleton.dart';

/// "Recent Incidents" — the highest-priority events happening now.
///
/// Local incidents within [nearbyRadiusMeters] of [userPosition] are flagged
/// with a "Nearby" badge so the user can immediately tell what's around them.
class TrendingIncidentsSection extends StatelessWidget {
  const TrendingIncidentsSection({
    super.key,
    this.pagePadding = 16,
    this.userPosition,
    this.nearbyRadiusMeters = 10000,
  });

  final double pagePadding;
  final Position? userPosition;
  final double nearbyRadiusMeters;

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
              child: TrendingSectionHeader(
                onViewAll: () => context.go('/search'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(height: 156, child: _body(context, state, items)),
          ],
        );
      },
    );
  }

  /// True when [incident] has coordinates within [nearbyRadiusMeters] of the
  /// user's current position.
  bool _isNearby(LocalIncident incident) {
    final pos = userPosition;
    if (pos == null || incident.lat == null || incident.lng == null) {
      return false;
    }
    final dist = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      incident.lat!,
      incident.lng!,
    );
    return dist <= nearbyRadiusMeters;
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
        itemBuilder: (context, _) => const TrendingCardSkeleton(),
      );
    }
    if (state.localError != null && items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pagePadding),
        child: TrendingErrorState(
          onRetry: () => context.read<IncidentFeedCubit>().loadFeed(null),
        ),
      );
    }
    if (items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pagePadding),
        child: TrendingEmptyState(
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
          LocalFeedItem(:final incident) => _LocalCard(
            incident: incident,
            isNearby: _isNearby(incident),
          ),
          GlobalFeedItem(:final event) => _GlobalCard(event: event),
        };
      },
    );
  }
}

// ─── Local incident card ─────────────────────────────────────────────────────

class _LocalCard extends StatelessWidget {
  const _LocalCard({required this.incident, this.isNearby = false});

  final LocalIncident incident;
  final bool isNearby;

  @override
  Widget build(BuildContext context) {
    return TrendingCardShell(
      onTap: () {
        HapticFeedback.selectionClick();
        context.push('/incidents/${incident.id}');
      },
      icon: _iconFor(incident.type),
      badge: incident.severity,
      title: incident.title,
      subtitle: incident.location,
      trailing: trendingTimeAgo(incident.timestamp),
      isNearby: isNearby,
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
    return TrendingCardShell(
      onTap: () {
        HapticFeedback.selectionClick();
        context.push('/gdacs/${event.eventId ?? ''}', extra: event);
      },
      icon: event.eventIcon,
      badge: 'Global',
      title: event.title,
      subtitle: event.affectedCountries ?? 'Global alert',
      trailing: trendingTimeAgo(event.date),
    );
  }
}
