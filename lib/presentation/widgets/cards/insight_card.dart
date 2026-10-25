import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';

/// A plain-language situation summary ("Around you" / "Around the world").
///
/// Sits in the feed as one slim strip (scope, risk, the first line of the
/// summary) so it never pushes the incidents down. Tapping it opens the full
/// summary, the advice and the key points in a bottom sheet.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, this.insight, this.isLoading = false});

  final IncidentInsight? insight;
  final bool isLoading;

  static String? _updated(DateTime? t) {
    if (t == null) return null;
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Updated just now';
    if (d.inMinutes < 60) return 'Updated ${d.inMinutes} min ago';
    if (d.inHours < 24) return 'Updated ${d.inHours} h ago';
    return 'Updated ${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final insight = this.insight;
    final local = insight?.scope != 'global';
    final loading = isLoading && insight == null;

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: insight == null ? null : () => showDetails(context, insight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: loading
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.discIcon,
                        ),
                      )
                    : Icon(
                        local ? Icons.near_me_rounded : Icons.public_rounded,
                        size: 18,
                        color: palette.discIcon,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          local ? 'Around you' : 'Around the world',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                        if (insight?.riskLevel != null) ...[
                          const SizedBox(width: 8),
                          _RiskPill(level: insight!.riskLevel!, compact: true),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      loading
                          ? 'Summarising what is happening…'
                          // One-line teaser: no room for formatting.
                          : AiMarkdown.plain(insight?.summary ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                  ],
                ),
              ),
              if (insight != null)
                Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
            ],
          ),
        ),
      ),
    );
  }

  /// The full summary, advice and key points in a bottom sheet.
  static void showDetails(BuildContext context, IncidentInsight insight) {
    HapticFeedback.selectionClick();
    final palette = HomePalette.of(context);
    final local = insight.scope != 'global';
    final updated = _updated(insight.generatedAt);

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
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
        ),
        child: SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: palette.disc,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      local ? Icons.near_me_rounded : Icons.public_rounded,
                      size: 22,
                      color: palette.discIcon,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          local ? 'Around you' : 'Around the world',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                        Text(
                          updated ?? 'Summary by Vanguard AI',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (insight.riskLevel != null)
                    _RiskPill(level: insight.riskLevel!),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AiText(
                  insight.summary,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.55,
                    color: palette.ink,
                  ),
                ),
              ),
              if (insight.advice != null && insight.advice!.isNotEmpty) ...[
                const SizedBox(height: 12),
                _AdviceRow(text: insight.advice!),
              ],
              if (insight.highlights.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Key points',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      for (final h in insight.highlights)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: palette.discIcon,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AiText(
                                  h,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: palette.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'AI summary of official and citizen reports. Always follow '
                'instructions from the authorities.',
                style: TextStyle(fontSize: 12, color: palette.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RiskPill extends StatelessWidget {
  const _RiskPill({required this.level, this.compact = false});

  final String level;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final tint = switch (level.toLowerCase()) {
      'severe' || 'high' => AppTint(
        AppColors.criticalBrick.withValues(alpha: 0.12),
        AppColors.criticalBrick,
      ),
      'moderate' => AppTint.of(context, AppTone.caution),
      'low' => AppTint.of(context, AppTone.aid),
      _ => AppTint(palette.disc, palette.discIcon),
    };
    final label = level.isEmpty
        ? level
        : '${level[0].toUpperCase()}${level.substring(1).toLowerCase()} risk';
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: tint.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: compact ? 10.5 : 11.5,
          fontWeight: FontWeight.w700,
          color: tint.ink,
        ),
      ),
    );
  }
}

/// "What to do": the single recommended action, on a light-blue strip.
class _AdviceRow extends StatelessWidget {
  const _AdviceRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.disc,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_rounded, size: 18, color: palette.discIcon),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'What to do  ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: palette.discIcon,
                    ),
                  ),
                  // Inline after the label, so markers are dropped, not drawn.
                  TextSpan(text: AiMarkdown.plain(text)),
                ],
              ),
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
    );
  }
}
