import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

/// One fact in the sheet's facts row.
typedef DisasterFact = ({IconData icon, String value, String label});

/// Shared bottom-sheet body for anything disaster-shaped on the map (an
/// incident pin or a hazard zone): artwork header, key facts, what we know,
/// one line of safety advice for the hazard, and a primary action.
class DisasterSheet extends StatelessWidget {
  const DisasterSheet({
    super.key,
    required this.hazard,
    required this.title,
    required this.severity,
    required this.facts,
    this.tag,
    this.description,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  /// Hazard type, e.g. "Flash Flood" (drives artwork, icon and advice).
  final String hazard;
  final String title;
  final String severity;

  /// Secondary pill next to severity, e.g. "Responding" or "Hazard zone".
  final String? tag;
  final List<DisasterFact> facts;
  final String? description;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  static IconData iconFor(String hazard) {
    final h = hazard.toLowerCase();
    if (h.contains('flash')) return Icons.flood_rounded;
    if (h.contains('flood')) return Icons.water_rounded;
    if (h.contains('landslide')) return Icons.terrain_rounded;
    if (h.contains('haze')) return Icons.blur_on_rounded;
    if (h.contains('fire')) return Icons.local_fire_department_rounded;
    if (h.contains('storm') || h.contains('thunder')) {
      return Icons.thunderstorm_rounded;
    }
    return Icons.warning_amber_rounded;
  }

  static String adviceFor(String hazard) {
    final h = hazard.toLowerCase();
    if (h.contains('flood')) {
      return 'Do not walk or drive through floodwater. Move to higher ground.';
    }
    if (h.contains('landslide')) {
      return 'Keep away from slopes and the area below them.';
    }
    if (h.contains('haze')) {
      return 'Limit time outdoors and wear a mask if you must go out.';
    }
    if (h.contains('fire')) {
      return 'Stay upwind and away from the smoke.';
    }
    if (h.contains('storm') || h.contains('thunder')) {
      return 'Stay indoors, away from windows, trees and poles.';
    }
    return 'Keep clear of this area and follow official instructions.';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final sev = severity.toLowerCase();
    final urgent = sev == 'critical' || sev == 'high';

    Widget pill(String text, {required Color bg, required Color ink}) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          12 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(
                    dimension: 64,
                    child: HazardArt(
                      hazard: hazard,
                      icon: iconFor(hazard),
                      iconSize: 26,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hazard.isNotEmpty)
                        Text(
                          hazard.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: palette.inkSoft,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          pill(
                            severity.isEmpty ? 'Unknown' : severity,
                            bg: urgent
                                ? AppColors.criticalBrick.withValues(
                                    alpha: 0.12,
                                  )
                                : palette.disc,
                            ink: urgent
                                ? AppColors.criticalBrick
                                : palette.discIcon,
                          ),
                          if (tag != null && tag!.isNotEmpty)
                            pill(tag!, bg: palette.disc, ink: palette.discIcon),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── Facts ──
            if (facts.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < facts.length; i++) ...[
                      if (i > 0)
                        Container(width: 1, height: 44, color: palette.border),
                      Expanded(
                        child: Column(
                          children: [
                            Icon(
                              facts[i].icon,
                              size: 20,
                              color: palette.discIcon,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              facts[i].value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: palette.ink,
                              ),
                            ),
                            Text(
                              facts[i].label,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // ── What we know ──
            if (description != null && description!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'What we know',
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description!.trim(),
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: palette.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ── Advice ──
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.disc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_rounded, size: 18, color: palette.discIcon),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      adviceFor(hazard),
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAction,
                icon: Icon(actionIcon ?? Icons.arrow_forward_rounded),
                label: Text(
                  actionLabel!,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
