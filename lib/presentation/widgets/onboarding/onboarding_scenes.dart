import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/rising_water.dart';

/// Animated, on-brand illustrations for the three onboarding slides. Each one
/// shows what its slide promises (warning, safe route, SOS) in the app's own
/// palette, loops gently, and holds a still final frame when the OS asks for
/// reduced motion.

/// Shared loop driver: a repeating 0..1 value, or a fixed 1.0 when animations
/// are disabled.
abstract class _SceneState<T extends StatefulWidget> extends State<T>
    with SingleTickerProviderStateMixin {
  Duration get period;

  late final AnimationController loop = AnimationController(
    vsync: this,
    duration: period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      loop
        ..stop()
        ..value = 1;
    } else if (!loop.isAnimating) {
      loop.repeat();
    }
  }

  @override
  void dispose() {
    loop.dispose();
    super.dispose();
  }

  /// 0..1 progress of [t] inside the window [start, end], eased.
  static double phase(
    double t,
    double start,
    double end, [
    Curve curve = Curves.easeOutCubic,
  ]) => curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
}

/// Soft brand disc every scene sits on, so the three read as one set.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 260,
      height: 240,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.08),
            ),
          ),
          Container(
            width: 168,
            height: 168,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.06),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 12, color: color),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.nunito(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 1. Early warning ─────────────────────────────────────────────────────

/// A phone whose bell rings as signal pulses spread out, a flood alert slides
/// in, and water rises inside the screen.
class EarlyWarningScene extends StatefulWidget {
  const EarlyWarningScene({super.key});

  @override
  State<EarlyWarningScene> createState() => _EarlyWarningSceneState();
}

class _EarlyWarningSceneState extends _SceneState<EarlyWarningScene> {
  @override
  Duration get period => const Duration(milliseconds: 4200);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _Backdrop(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) {
          final t = loop.value;
          final alertIn = _SceneState.phase(t, 0.12, 0.30);
          final alertOut = _SceneState.phase(t, 0.88, 1.0, Curves.easeIn);
          final ring =
              math.sin(t * math.pi * 14) *
              (1 - _SceneState.phase(t, 0.0, 0.45, Curves.linear));
          return Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                _pulse(cs.primary, ((t * 1.5) + i / 3) % 1),
              Container(
                width: 112,
                height: 184,
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: cs.primary.withValues(alpha: 0.25),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: 0.12),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned(
                        top: 8,
                        child: Container(
                          width: 34,
                          height: 5,
                          decoration: BoxDecoration(
                            color: cs.onSurface.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: RisingWater(
                          height: 26 + 22 * _SceneState.phase(t, 0.2, 0.7),
                          color: cs.primary.withValues(alpha: 0.28),
                        ),
                      ),
                      Transform.rotate(
                        angle: ring * 0.35,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.notifications_active_rounded,
                            color: cs.primary,
                            size: 28,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 22 - 10 * (1 - alertIn),
                        left: 8,
                        right: 8,
                        child: Opacity(
                          opacity: alertIn * (1 - alertOut),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.navy.withValues(alpha: 0.12),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.water_drop_rounded,
                                  size: 14,
                                  color: cs.error,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Flood alert',
                                        style: GoogleFonts.nunito(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                      Text(
                                        '2 km away',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.nunito(
                                          fontSize: 8,
                                          color: AppColors.steelBlue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _pulse(Color color, double p) {
    final size = 120 + 110 * p;
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: 0.35 * (1 - p)),
            width: 2,
          ),
        ),
      ),
    );
  }
}

// ─── 2. Routes to safety ──────────────────────────────────────────────────

/// A small map where the route draws itself from the user, curves around a
/// hazard zone, and reaches a shelter.
class SafeRouteScene extends StatefulWidget {
  const SafeRouteScene({super.key});

  @override
  State<SafeRouteScene> createState() => _SafeRouteSceneState();
}

class _SafeRouteSceneState extends _SceneState<SafeRouteScene> {
  @override
  Duration get period => const Duration(milliseconds: 4200);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _Backdrop(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) {
          final t = loop.value;
          final draw = _SceneState.phase(t, 0.08, 0.62, Curves.easeInOutCubic);
          final arrive = _SceneState.phase(t, 0.6, 0.72, Curves.easeOutBack);
          final fadeOut = _SceneState.phase(t, 0.9, 1.0, Curves.easeIn);
          return Opacity(
            opacity: 1 - fadeOut * 0.6,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 200,
                  height: 150,
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.12),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: CustomPaint(
                      painter: _MapPainter(
                        progress: draw,
                        pulse: (t * 3) % 1,
                        road: cs.primary.withValues(alpha: 0.10),
                        route: cs.primary,
                        hazard: cs.error,
                        user: cs.primary,
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: 22,
                            top: 16,
                            child: Transform.scale(
                              scale: arrive,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: AppColors.successGreen,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: cs.surface,
                                    width: 2.5,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.home_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Opacity(
                  opacity: arrive.clamp(0.0, 1.0),
                  child: const _Chip(
                    icon: Icons.verified_rounded,
                    label: 'Shelter · 1.2 km · Safe',
                    color: AppColors.successGreen,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.progress,
    required this.pulse,
    required this.road,
    required this.route,
    required this.hazard,
    required this.user,
  });

  final double progress;
  final double pulse;
  final Color road;
  final Color route;
  final Color hazard;
  final Color user;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final roads = Paint()
      ..color = road
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas
      ..drawLine(Offset(0, h * 0.30), Offset(w, h * 0.22), roads)
      ..drawLine(Offset(0, h * 0.72), Offset(w, h * 0.80), roads)
      ..drawLine(Offset(w * 0.30, 0), Offset(w * 0.24, h), roads)
      ..drawLine(Offset(w * 0.72, 0), Offset(w * 0.78, h), roads);

    // Hazard zone the route avoids.
    final hz = Offset(w * 0.55, h * 0.56);
    canvas
      ..drawCircle(hz, 26, Paint()..color = hazard.withValues(alpha: 0.14))
      ..drawCircle(
        hz,
        26,
        Paint()
          ..color = hazard.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

    // Route: user (bottom-left) → around the hazard → shelter (top-right).
    final start = Offset(w * 0.16, h * 0.84);
    final end = Offset(w - 37, 31);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(w * 0.22, h * 0.30, w * 0.40, h * 0.18, w * 0.62, h * 0.24)
      ..quadraticBezierTo(w * 0.74, h * 0.27, end.dx, end.dy);
    final PathMetric metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);
    canvas.drawPath(
      drawn,
      Paint()
        ..color = route
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // User position with a soft pulse.
    canvas
      ..drawCircle(
        start,
        8 + 10 * pulse,
        Paint()..color = user.withValues(alpha: 0.25 * (1 - pulse)),
      )
      ..drawCircle(start, 8, Paint()..color = Colors.white)
      ..drawCircle(start, 5.5, Paint()..color = user);
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.progress != progress || old.pulse != pulse;
}

// ─── 3. One-tap SOS ───────────────────────────────────────────────────────

/// The SOS button pulses; what it sends appears around it one by one.
class SosScene extends StatefulWidget {
  const SosScene({super.key});

  @override
  State<SosScene> createState() => _SosSceneState();
}

class _SosSceneState extends _SceneState<SosScene> {
  @override
  Duration get period => const Duration(milliseconds: 4200);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _Backdrop(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) {
          final t = loop.value;
          final press =
              1 -
              0.06 *
                  math.sin(
                    _SceneState.phase(t, 0.0, 0.12, Curves.linear) * math.pi,
                  );
          final fadeOut = _SceneState.phase(t, 0.9, 1.0, Curves.easeIn);
          Widget chip(double start, Alignment at, _Chip c) {
            final p = _SceneState.phase(
              t,
              start,
              start + 0.12,
              Curves.easeOutBack,
            );
            return Align(
              alignment: at,
              child: Opacity(
                opacity: p.clamp(0.0, 1.0) * (1 - fadeOut),
                child: Transform.scale(scale: 0.6 + 0.4 * p, child: c),
              ),
            );
          }

          return _Backdrop(
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < 3; i++) _ripple(((t * 1.5) + i / 3) % 1),
                Transform.scale(
                  scale: press,
                  child: Container(
                    width: 104,
                    height: 104,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFE5484D), AppColors.urgencyRed],
                      ),
                      border: Border.all(color: cs.surface, width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.urgencyRed.withValues(alpha: 0.35),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Text(
                      'SOS',
                      style: GoogleFonts.outfit(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
                chip(
                  0.22,
                  const Alignment(-1.0, -0.84),
                  _Chip(
                    icon: Icons.location_on_rounded,
                    label: 'Location sent',
                    color: cs.primary,
                  ),
                ),
                chip(
                  0.40,
                  const Alignment(1.0, 0.66),
                  const _Chip(
                    icon: Icons.medical_information_rounded,
                    label: 'Medical info',
                    color: AppColors.criticalBrick,
                  ),
                ),
                chip(
                  0.58,
                  const Alignment(-0.9, 1.0),
                  const _Chip(
                    icon: Icons.groups_rounded,
                    label: 'Team notified',
                    color: AppColors.successGreen,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _ripple(double p) {
    final size = 104 + 120 * p;
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.urgencyRed.withValues(alpha: 0.12 * (1 - p)),
        ),
      ),
    );
  }
}
