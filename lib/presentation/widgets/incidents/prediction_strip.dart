import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';
import 'package:vanguard_mobile/data/model/incidents/hazard_prediction.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';
import 'package:vanguard_mobile/domain/incidents/predictions_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';

/// "Predicted · AI early warnings" — warning-level hazard predictions, kept
/// apart from (and above) reported incidents and always marked as not
/// confirmed. Hidden when there are none.
class PredictionStrip extends StatelessWidget {
  const PredictionStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final caution = AppTint.of(context, AppTone.caution);
    return BlocBuilder<PredictionsCubit, PredictionsState>(
      builder: (context, state) {
        final items = state.predictions;
        if (items.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: caution.ink,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Predicted',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: caution.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'AI early warnings · not confirmed',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: caution.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => _PredictionCard(
                    prediction: items[i],
                    onTap: () => _showDetail(context, items[i]),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static IconData iconFor(String hazard) {
    final h = hazard.toLowerCase();
    if (h.contains('flash')) return Icons.flood_rounded;
    if (h.contains('flood')) return Icons.water_rounded;
    if (h.contains('landslide')) return Icons.terrain_rounded;
    if (h.contains('haze')) return Icons.blur_on_rounded;
    if (h.contains('fire')) return Icons.local_fire_department_rounded;
    if (h.contains('storm') || h.contains('cyclone')) {
      return Icons.thunderstorm_rounded;
    }
    if (h.contains('earthquake')) return Icons.public_rounded;
    if (h.contains('tsunami')) return Icons.waves_rounded;
    return Icons.warning_amber_rounded;
  }

  static void _showDetail(BuildContext context, HazardPrediction p) {
    HapticFeedback.selectionClick();
    final palette = HomePalette.of(context);
    final caution = AppTint.of(context, AppTone.caution);
    final facts = [
      ?p.timing,
      ?p.confidenceLabel,
      if (p.distanceKm != null) '${p.distanceKm!.toStringAsFixed(0)} km away',
    ];
    final updated = p.generatedAt == null
        ? null
        : DateFormat('d MMM, h:mm a').format(p.generatedAt!.myr);

    // Advisories can be long: the sheet may grow to 85% of the screen and its
    // details scroll, while the map button stays pinned at the bottom.
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: caution.bg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              iconFor(p.hazardType),
                              color: caution.ink,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.headline,
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: palette.ink,
                                  ),
                                ),
                                Text(
                                  p.place,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: palette.inkSoft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (facts.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          facts.join(' · '),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: palette.ink,
                          ),
                        ),
                      ],
                      if (p.advisory != null) ...[
                        const SizedBox(height: 10),
                        AiText(
                          p.advisory!,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: palette.ink,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: caution.bg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          p.observed
                              ? 'River gauges show these conditions now. This is an '
                                    'automatic alert, not an official order. Follow '
                                    'official announcements; call 999 if in danger.'
                              : 'This is an AI early warning, not a confirmed '
                                    'incident or an official order. Stay alert, follow '
                                    'official announcements, and call 999 if in danger.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: caution.ink,
                          ),
                        ),
                      ),
                      if (updated != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Updated $updated',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (p.lat != null && p.lng != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      context.go(
                        MapFocus(
                          point: LatLng(p.lat!, p.lng!),
                          name: '${p.headline} · ${p.district}',
                        ).toLocation(),
                      );
                    },
                    icon: const Icon(Icons.map_rounded, size: 18),
                    label: const Text(
                      'View area on map',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.discIcon,
                      side: BorderSide(color: palette.discIcon),
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({required this.prediction, required this.onTap});

  final HazardPrediction prediction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final caution = AppTint.of(context, AppTone.caution);
    final p = prediction;
    final sub = [
      ?p.timing,
      if (p.distanceKm != null) '${p.distanceKm!.toStringAsFixed(0)} km',
    ].join(' · ');

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 230,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            // Caution outline: sets it apart from reported-incident cards.
            border: Border.all(color: caution.ink.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: caution.bg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  PredictionStrip.iconFor(p.hazardType),
                  size: 20,
                  color: caution.ink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: caution.ink,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
