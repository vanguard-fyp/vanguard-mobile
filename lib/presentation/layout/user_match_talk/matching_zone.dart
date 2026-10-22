import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// The "matching zone": the user at the centre of soft range rings. While
/// [active], pulses travel outward like a signal looking for someone nearby;
/// otherwise it rests. Holds still when the OS asks for reduced motion.
class MatchingZone extends StatefulWidget {
  const MatchingZone({
    super.key,
    required this.active,
    this.icon,
    this.size = 220,
  });

  final bool active;
  final IconData? icon;
  final double size;

  @override
  State<MatchingZone> createState() => _MatchingZoneState();
}

class _MatchingZoneState extends State<MatchingZone>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(MatchingZone old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  void _sync() {
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.active && !still) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            // Static range rings.
            for (final f in [1.0, 0.72, 0.46])
              Container(
                width: s * f,
                height: s * f,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.discIcon.withValues(alpha: 0.04),
                  border: Border.all(
                    color: palette.discIcon.withValues(alpha: 0.12),
                  ),
                ),
              ),
            // Outgoing pulses while searching.
            if (widget.active)
              for (var i = 0; i < 2; i++)
                Builder(
                  builder: (_) {
                    final p = (_pulse.value + i / 2) % 1;
                    final d = s * (0.30 + 0.70 * p);
                    return Container(
                      width: d,
                      height: d,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.discIcon.withValues(
                            alpha: 0.40 * (1 - p),
                          ),
                          width: 2,
                        ),
                      ),
                    );
                  },
                ),
            Container(
              width: s * 0.30,
              height: s * 0.30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.hero,
                ),
                border: Border.all(color: palette.surface, width: 3),
              ),
              child: Icon(
                widget.icon ?? Icons.person_rounded,
                color: Colors.white,
                size: s * 0.14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
