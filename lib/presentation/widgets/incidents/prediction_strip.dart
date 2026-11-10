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
    final ai = AppTint.of(context, AppTone.assist);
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
                    color: ai.ink,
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
                      color: ai.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'AI early warnings · not confirmed',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: ai.ink,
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => PredictionDetailSheet(
        prediction: p,
        onViewMap: p.lat == null || p.lng == null
            ? null
            : () {
                Navigator.pop(ctx);
                context.go(
                  MapFocus(
                    point: LatLng(p.lat!, p.lng!),
                    name: p.headline,
                    place: p.place,
                  ).toLocation(),
                );
              },
      ),
    );
  }
}

/// Detail sheet for one prediction, in the app's navy / sky-blue system:
/// header → three fact tiles → advisory (clamped, "View more") → a quiet
/// disclaimer → the map action pinned at the bottom.
class PredictionDetailSheet extends StatefulWidget {
  const PredictionDetailSheet({
    super.key,
    required this.prediction,
    this.onViewMap,
  });

  final HazardPrediction prediction;
  final VoidCallback? onViewMap;

  /// Advisory lines shown before "View more".
  static const collapsedLines = 4;

  @override
  State<PredictionDetailSheet> createState() => _PredictionDetailSheetState();
}

class _PredictionDetailSheetState extends State<PredictionDetailSheet> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final ai = AppTint.of(context, AppTone.assist);
    final p = widget.prediction;
    final updated = p.generatedAt == null
        ? null
        : DateFormat('d MMM, h:mm a').format(p.generatedAt!.myr);

    final tiles = [
      if (p.timing != null)
        (Icons.schedule_rounded, p.observed ? 'Status' : 'Expected', p.observed ? 'Now' : p.timing!.replaceFirst('Within ', '')),
      if (p.confidenceLabel != null)
        (Icons.insights_rounded, 'Confidence', p.confidenceLabel!.replaceFirst(' confidence', '')),
      if (p.distanceKm != null)
        (Icons.near_me_rounded, 'Distance', '${p.distanceKm!.toStringAsFixed(0)} km'),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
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
                    // ── Header ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: palette.disc, shape: BoxShape.circle),
                          child: Icon(PredictionStrip.iconFor(p.hazardType), color: palette.discIcon),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _AiChip(tint: ai, observed: p.observed),
                              const SizedBox(height: 6),
                              Text(
                                p.headline,
                                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: palette.ink, height: 1.2),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(Icons.place_outlined, size: 14, color: palette.inkSoft),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      p.place,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13.5, color: palette.inkSoft),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // ── Facts ──
                    if (tiles.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          for (var i = 0; i < tiles.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _FactTile(icon: tiles[i].$1, label: tiles[i].$2, value: tiles[i].$3),
                            ),
                          ],
                        ],
                      ),
                    ],

                    // ── Advisory ──
                    if (p.advisory != null) ...[
                      const SizedBox(height: 12),
                      _AdvisoryCard(
                        text: p.advisory!,
                        expanded: _expanded,
                        onToggle: () => setState(() => _expanded = !_expanded),
                      ),
                    ],

                    // ── Disclaimer ──
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, size: 15, color: palette.inkSoft),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p.observed
                                ? 'Automatic alert from river gauges, not an official order. '
                                      'Follow official announcements; call 999 if in danger.'
                                : 'AI early warning, not a confirmed incident or official order. '
                                      'Follow official announcements; call 999 if in danger.',
                            style: TextStyle(fontSize: 12, height: 1.4, color: palette.inkSoft),
                          ),
                        ),
                      ],
                    ),
                    if (updated != null) ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 21),
                        child: Text('Updated $updated', style: TextStyle(fontSize: 12, color: palette.inkSoft)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.onViewMap != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: FilledButton.icon(
                  onPressed: widget.onViewMap,
                  icon: const Icon(Icons.map_rounded, size: 18),
                  label: const Text('View area on map', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              )
            else
              const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

/// Small "AI early warning" label in the app's AI (assist) tint.
class _AiChip extends StatelessWidget {
  const _AiChip({required this.tint, required this.observed});

  final AppTint tint;
  final bool observed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: tint.bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(observed ? Icons.sensors_rounded : Icons.auto_awesome_rounded, size: 12, color: tint.ink),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              observed ? 'Gauge alert · not confirmed' : 'AI early warning · not confirmed',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tint.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _FactTile extends StatelessWidget {
  const _FactTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: palette.discIcon),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(fontSize: 11, color: palette.inkSoft)),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: palette.ink),
          ),
        ],
      ),
    );
  }
}

/// The AI advisory, clamped to [PredictionDetailSheet.collapsedLines] with a
/// "View more" toggle that only appears when the text is actually longer.
class _AdvisoryCard extends StatelessWidget {
  const _AdvisoryCard({required this.text, required this.expanded, required this.onToggle});

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final style = TextStyle(fontSize: 14, height: 1.45, color: palette.ink);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(text: AiText.plain(text), style: style),
            maxLines: PredictionDetailSheet.collapsedLines,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: constraints.maxWidth);
          final overflows = painter.didExceedMaxLines;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Advisory',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: palette.ink),
              ),
              const SizedBox(height: 6),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: expanded || !overflows
                    ? AiText(text, style: style)
                    : AiText(
                        text,
                        style: style,
                        maxLines: PredictionDetailSheet.collapsedLines,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              if (overflows)
                TextButton(
                  onPressed: onToggle,
                  style: TextButton.styleFrom(
                    foregroundColor: palette.discIcon,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(expanded ? 'View less' : 'View more', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18),
                    ],
                  ),
                )
              else
                const SizedBox(height: 6),
            ],
          );
        },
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
    final ai = AppTint.of(context, AppTone.assist);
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
            // AI-tint outline: sets it apart from reported-incident cards
            // without leaving the app's blue family.
            border: Border.all(color: ai.ink.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  PredictionStrip.iconFor(p.hazardType),
                  size: 20,
                  color: palette.discIcon,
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
                          color: ai.ink,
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
