import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';

/// A card presenting an AI-generated situational [IncidentInsight].
///
/// Collapsed by default: it shows the header, risk badge, and a two-line
/// summary preview so it stays compact and doesn't dominate the feed. Tapping
/// the header expands it to reveal the full summary, bullet highlights, and the
/// advice callout.
class InsightCard extends StatefulWidget {
  const InsightCard({super.key, this.insight, this.isLoading = false});

  final IncidentInsight? insight;
  final bool isLoading;

  @override
  State<InsightCard> createState() => _InsightCardState();
}

class _InsightCardState extends State<InsightCard> {
  bool _expanded = false;

  bool get _hasDetail {
    final insight = widget.insight;
    if (insight == null) return false;
    return insight.highlights.isNotEmpty ||
        (insight.advice != null && insight.advice!.isNotEmpty) ||
        insight.summary.length > 90;
  }

  void _toggle() {
    if (_hasDetail) setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final insight = widget.insight;

    // The whole card is one tap target so tapping anywhere — the header, the
    // summary, or the "Tap to read more" hint — expands/collapses it.
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: _hasDetail ? _toggle : null,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.primaryContainer.withValues(alpha: 0.55),
                cs.surfaceContainerHighest.withValues(alpha: 0.35),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Text(
                    'AI Insight',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: cs.primary,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const Spacer(),
                  if (insight?.riskLevel != null)
                    _RiskBadge(level: insight!.riskLevel!),
                  if (_hasDetail) ...[
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: cs.primary,
                        size: 22,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (widget.isLoading && insight == null)
                const _LoadingLines()
              else if (insight != null) ...[
                // Summary: 2-line preview collapsed, full text expanded.
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child: Text(
                    insight.summary,
                    maxLines: _expanded ? null : 2,
                    overflow: _expanded ? null : TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ),
                if (_expanded) ...[
                  if (insight.highlights.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final h in insight.highlights)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 6,
                              color: cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                h,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (insight.advice != null && insight.advice!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _AdviceCallout(text: insight.advice!),
                  ],
                ] else if (_hasDetail) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        'Tap to read more',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: cs.primary,
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RiskBadge extends StatelessWidget {
  const _RiskBadge({required this.level});

  final String level;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = AppSemanticColors.of(context);
    final Color color = switch (level.toLowerCase()) {
      'severe' || 'high' => cs.error,
      'moderate' => sem.warning,
      _ => sem.success,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        level.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _AdviceCallout extends StatelessWidget {
  const _AdviceCallout({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.tips_and_updates_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingLines extends StatelessWidget {
  const _LoadingLines();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget line(double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: 12,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.onSurface.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: cs.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Generating insight…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 12),
        line(1.0),
        line(0.9),
        line(0.6),
      ],
    );
  }
}
