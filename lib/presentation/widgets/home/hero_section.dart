import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';

/// A warm "situation overview" header for the home screen.
///
/// Presents an at-a-glance risk level (derived from the highest AI priority
/// score among active local incidents), the resolved location name, and the
/// current date & time. When the risk is elevated or high, a gentle pulsing
/// ring animates around the risk badge — alive, but calm and reassuring.
class HeroSection extends StatelessWidget {
  const HeroSection({
    super.key,
    required this.topAiScore,
    required this.locationName,
  });

  /// Highest [aiPriorityScore] among active local incidents (0–100), or null.
  final int? topAiScore;

  /// Human-readable resolved place name (e.g. "Kuala Lumpur").
  final String locationName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final level = _RiskLevel.fromScore(topAiScore);
    final now = DateTime.now();
    final dateLabel = DateFormat('EEEE, d MMM • h:mm a').format(now);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cs.primaryContainer,
            Color.lerp(cs.primaryContainer, cs.primary, 0.45)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Situation Overview',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                        color: cs.onPrimaryContainer.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      level.headline,
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _RiskBadge(level: level),
            ],
          ),
          const SizedBox(height: 18),
          _InfoRow(
            icon: Icons.location_on_rounded,
            text: locationName.trim().isEmpty ? 'Locating you…' : locationName,
            color: cs.onPrimaryContainer,
          ),
          const SizedBox(height: 8),
          _InfoRow(
            icon: Icons.schedule_rounded,
            text: dateLabel,
            color: cs.onPrimaryContainer.withValues(alpha: 0.85),
          ),
        ],
      ),
    );
  }
}

// ─── Risk level model ───────────────────────────────────────────────────────

enum _RiskLevel {
  allClear,
  elevated,
  high;

  factory _RiskLevel.fromScore(int? score) {
    if (score == null || score <= 40) return _RiskLevel.allClear;
    if (score <= 70) return _RiskLevel.elevated;
    return _RiskLevel.high;
  }

  String get label => switch (this) {
    _RiskLevel.allClear => 'All Clear',
    _RiskLevel.elevated => 'Elevated',
    _RiskLevel.high => 'High Risk',
  };

  String get headline => switch (this) {
    _RiskLevel.allClear => 'All clear near you',
    _RiskLevel.elevated => 'Stay alert nearby',
    _RiskLevel.high => 'High risk nearby',
  };

  IconData get icon => switch (this) {
    _RiskLevel.allClear => Icons.verified_rounded,
    _RiskLevel.elevated => Icons.warning_amber_rounded,
    _RiskLevel.high => Icons.error_rounded,
  };

  bool get shouldPulse =>
      this == _RiskLevel.elevated || this == _RiskLevel.high;

  Color color(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = AppSemanticColors.of(context);
    return switch (this) {
      _RiskLevel.allClear => sem.success,
      _RiskLevel.elevated => sem.warning,
      _RiskLevel.high => cs.error,
    };
  }

  Color onColor(BuildContext context) {
    final sem = AppSemanticColors.of(context);
    return switch (this) {
      _RiskLevel.allClear => sem.onSuccess,
      _RiskLevel.elevated => sem.onWarning,
      _RiskLevel.high => Theme.of(context).colorScheme.onError,
    };
  }
}

// ─── Info row (icon + text) ─────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Risk badge with calm pulse animation ───────────────────────────────────

class _RiskBadge extends StatefulWidget {
  const _RiskBadge({required this.level});

  final _RiskLevel level;

  @override
  State<_RiskBadge> createState() => _RiskBadgeState();
}

class _RiskBadgeState extends State<_RiskBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.level.shouldPulse) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _RiskBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level.shouldPulse && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.level.shouldPulse && _controller.isAnimating) {
      _controller
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.level.color(context);
    final onColor = widget.level.onColor(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 84,
          height: 60,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (widget.level.shouldPulse)
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = _controller.value;
                    return Container(
                      width: 52 + (30 * t),
                      height: 52 + (30 * t),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: (1 - t) * 0.28),
                      ),
                    );
                  },
                ),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(widget.level.icon, color: onColor, size: 26),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.level.label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
