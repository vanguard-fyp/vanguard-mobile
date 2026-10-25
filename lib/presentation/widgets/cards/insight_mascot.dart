import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/insight_card.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';

/// The mascot pops up from the bottom with a speech bubble that tells the
/// insight in plain words. "Got it" tucks it away (the slim [InsightCard]
/// strip stays on the page); "See details" opens the full summary sheet.
///
/// Motion: the mascot springs up (elastic), the bubble grows out of it a
/// beat later, and the mascot keeps a gentle bob while it talks.
Future<void> showInsightMascot(BuildContext context, IncidentInsight insight) {
  HapticFeedback.lightImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (ctx, _, _) => _MascotPopup(insight: insight),
    transitionBuilder: (ctx, anim, _, child) => child,
  );
}

class _MascotPopup extends StatefulWidget {
  const _MascotPopup({required this.insight});

  final IncidentInsight insight;

  @override
  State<_MascotPopup> createState() => _MascotPopupState();
}

class _MascotPopupState extends State<_MascotPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob;

  @override
  void initState() {
    super.initState();
    _bob = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final insight = widget.insight;
    final local = insight.scope != 'global';
    // The route's own animation drives the entrance (and the exit, reversed).
    final route = ModalRoute.of(context)!.animation!;
    final mascotIn = CurvedAnimation(
      parent: route,
      curve: const Interval(0, 0.75, curve: Curves.elasticOut),
      reverseCurve: Curves.easeIn,
    );
    final bubbleIn = CurvedAnimation(
      parent: route,
      curve: const Interval(0.3, 1, curve: Curves.easeOutBack),
      reverseCurve: Curves.easeIn,
    );

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Speech bubble ──
                FadeTransition(
                  opacity: bubbleIn,
                  child: ScaleTransition(
                    scale: bubbleIn,
                    alignment: Alignment.bottomLeft,
                    child: _Bubble(
                      insight: insight,
                      local: local,
                      onGotIt: () => Navigator.of(context).pop(),
                      onDetails: () {
                        final nav = Navigator.of(context);
                        final parent = nav.context;
                        nav.pop();
                        InsightCard.showDetails(parent, insight);
                      },
                    ),
                  ),
                ),
                // ── Mascot ──
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: AnimatedBuilder(
                    animation: Listenable.merge([mascotIn, _bob]),
                    builder: (context, child) {
                      final t = mascotIn.value;
                      final bob = math.sin(_bob.value * math.pi) * 4;
                      return Transform.translate(
                        offset: Offset(0, (1 - t) * 140 - bob),
                        child: Transform.rotate(
                          angle: (1 - t) * -0.3 + (_bob.value - 0.5) * 0.06,
                          child: Opacity(
                            opacity: route.value.clamp(0.0, 1.0),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 84,
                      height: 84,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: palette.disc, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/cartoons/meow-cute.png',
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.pets_rounded,
                            color: palette.discIcon,
                            size: 36,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.insight,
    required this.local,
    required this.onGotIt,
    required this.onDetails,
  });

  final IncidentInsight insight;
  final bool local;
  final VoidCallback onGotIt;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final risk = insight.riskLevel;
    final riskTint = switch (risk?.toLowerCase()) {
      'severe' || 'high' => AppTint(
        AppColors.criticalBrick.withValues(alpha: 0.12),
        AppColors.criticalBrick,
      ),
      'moderate' => AppTint.of(context, AppTone.caution),
      'low' => AppTint.of(context, AppTone.aid),
      _ => AppTint(palette.disc, palette.discIcon),
    };

    return CustomPaint(
      painter: _TailPainter(color: palette.surface),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    local
                        ? 'Hi! Here is what is happening around you'
                        : 'Hi! Here is what is happening worldwide',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                      height: 1.25,
                    ),
                  ),
                ),
                if (risk != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: riskTint.bg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${risk[0].toUpperCase()}${risk.substring(1).toLowerCase()} risk',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: riskTint.ink,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            AiText(
              insight.summary,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, height: 1.5, color: palette.ink),
            ),
            if (insight.advice != null && insight.advice!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.disc,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_rounded,
                      size: 18,
                      color: palette.discIcon,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AiText(
                        insight.advice!,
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
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: onDetails,
                  style: TextButton.styleFrom(
                    foregroundColor: palette.discIcon,
                  ),
                  child: const Text(
                    'See details',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: onGotIt,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(110, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Got it',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Small triangular tail under the bubble, pointing at the mascot.
class _TailPainter extends CustomPainter {
  _TailPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 12;
    canvas.drawPath(
      Path()
        ..moveTo(44, y - 1)
        ..lineTo(70, y - 1)
        ..lineTo(52, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}
