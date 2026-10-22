import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Themed header art for the account-security pages (change password, 2FA).
///
/// A navy medallion with [icon] on soft light-blue rings, with two small
/// satellite badges. It breathes gently; with [busy] a ring spins around the
/// medallion instead, so it doubles as the loading state.
class SecurityHero extends StatefulWidget {
  const SecurityHero({
    super.key,
    required this.icon,
    this.badges = const [Icons.key_rounded, Icons.verified_user_rounded],
    this.title,
    this.subtitle,
    this.busy = false,
    this.size = 168,
  });

  final IconData icon;
  final List<IconData> badges;
  final String? title;
  final String? subtitle;
  final bool busy;
  final double size;

  @override
  State<SecurityHero> createState() => _SecurityHeroState();
}

class _SecurityHeroState extends State<SecurityHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final s = widget.size;
    final core = s * 0.42;

    Widget badge(IconData icon) => Container(
      width: s * 0.24,
      height: s * 0.24,
      decoration: BoxDecoration(
        color: palette.surface,
        shape: BoxShape.circle,
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.primary.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, size: s * 0.12, color: palette.discIcon),
    );

    final art = SizedBox.square(
      dimension: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // Soft 0→1→0 wave for the breathing ring.
          final wave = (1 - math.cos(t * 2 * math.pi)) / 2;
          return Stack(
            alignment: Alignment.center,
            children: [
              // Outer halo.
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  color: palette.disc.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
              ),
              // Breathing ring.
              Container(
                width: s * (0.7 + 0.06 * wave),
                height: s * (0.7 + 0.06 * wave),
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.discIcon.withValues(
                      alpha: 0.18 + 0.12 * wave,
                    ),
                    width: 1.5,
                  ),
                ),
              ),
              if (widget.busy)
                Transform.rotate(
                  angle: t * 2 * math.pi,
                  child: SizedBox.square(
                    dimension: core + 18,
                    child: CircularProgressIndicator(
                      value: 0.28,
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      color: palette.discIcon,
                    ),
                  ),
                ),
              // Medallion.
              Container(
                width: core,
                height: core,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(palette.primary, Colors.white, 0.18)!,
                      palette.primary,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: palette.primary.withValues(alpha: 0.3),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Icon(
                  widget.icon,
                  size: core * 0.46,
                  color: Colors.white,
                ),
              ),
              if (widget.badges.isNotEmpty)
                Positioned(
                  top: s * 0.08,
                  right: s * 0.06,
                  child: badge(widget.badges.first),
                ),
              if (widget.badges.length > 1)
                Positioned(
                  bottom: s * 0.08,
                  left: s * 0.06,
                  child: badge(widget.badges[1]),
                ),
            ],
          );
        },
      ),
    );

    if (widget.title == null && widget.subtitle == null) return art;
    return Column(
      children: [
        art,
        if (widget.title != null) ...[
          const SizedBox(height: 18),
          Text(
            widget.title!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
        ],
        if (widget.subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: palette.inkSoft,
            ),
          ),
        ],
      ],
    );
  }
}
