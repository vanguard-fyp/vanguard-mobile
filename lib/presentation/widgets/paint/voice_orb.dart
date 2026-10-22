import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

/// The AI call's "presence": a sphere of glowing particles whose surface
/// ripples into flame-like lobes. Its motion follows the call state:
///
/// * idle – slow breathing, almost round
/// * listening – restless, fast flicker (the caller is talking)
/// * thinking – a calm swirl
/// * speaking – rhythmic bursts, like a voice
///
/// Parameters ease between states, so the orb never jumps. Drawn in the
/// app's blues for both themes: on a dark page it glows on its own; on a
/// light page it gets a navy glass body so the weave can glow inside it.
class VoiceOrb extends StatefulWidget {
  const VoiceOrb({super.key, required this.status, this.size = 250});

  final AIAssistantStatus status;
  final double size;

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

/// Motion settings for one state.
class _Mood {
  const _Mood(this.amp, this.speed, this.spin, this.glow, this.voice);

  /// Surface displacement (fraction of the radius).
  final double amp;

  /// How fast the surface waves travel.
  final double speed;

  /// Rotation speed of the whole sphere.
  final double spin;

  /// Halo strength.
  final double glow;

  /// How strongly a speech-like rhythm pumps the surface.
  final double voice;

  static _Mood of(AIAssistantStatus s) => switch (s) {
    AIAssistantStatus.listening => const _Mood(0.30, 2.6, 0.55, 0.85, 0.0),
    AIAssistantStatus.thinking => const _Mood(0.18, 1.0, 1.6, 0.55, 0.0),
    AIAssistantStatus.speaking => const _Mood(0.18, 1.6, 0.45, 0.70, 1.0),
    _ => const _Mood(0.13, 0.7, 0.25, 0.45, 0.0),
  };
}

class _VoiceOrbState extends State<VoiceOrb>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  // Live (eased) values the painter reads.
  double _t = 0, _phase = 0, _angle = 0;
  double _amp = 0.06, _speed = 0.6, _spin = 0.25, _glow = 0.4, _voice = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    final target = _Mood.of(widget.status);
    // Ease towards the target over roughly a third of a second.
    final k = 1 - math.exp(-dt * 3.5);
    double ease(double from, double to) => from + (to - from) * k;
    setState(() {
      _amp = ease(_amp, target.amp);
      _speed = ease(_speed, target.speed);
      _spin = ease(_spin, target.spin);
      _glow = ease(_glow, target.glow);
      _voice = ease(_voice, target.voice);
      _t += dt;
      _phase += dt * _speed;
      _angle += dt * _spin;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Speech-like envelope: two beating sines, clipped to positive pulses.
    final talk =
        (math.sin(_t * 7.3) * 0.6 + math.sin(_t * 3.1) * 0.4).clamp(0.0, 1.0) *
        _voice;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _OrbPainter(
            phase: _phase,
            angle: _angle,
            amp: _amp + talk * 0.16,
            glow: _glow + talk * 0.25,
            flicker: widget.status == AIAssistantStatus.listening ? _t : null,
            core: dark ? const Color(0xFFCFDDFA) : AppColors.primaryDeep,
            edge: dark ? AppColors.primaryDeep : AppColors.heroNavy,
            halo: dark ? const Color(0xFF6F93E0) : const Color(0xFF7C9BE0),
            additive: dark,
          ),
        ),
      ),
    );
  }
}

/// Shells, inner to outer: (radius scale, flare, opacity, ring count).
/// The woven body, then two looser outer weaves that flare further and fade;
/// because they are whole rings, the flames stay attached to the ball.
const _shells = [
  (1.0, 1.0, 1.0, 34),
  (1.09, 2.1, 0.5, 18),
  (1.2, 3.3, 0.22, 11),
];

/// Depth buckets per shell (front-to-back shading without per-dot paints).
const _buckets = 6;

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.phase,
    required this.angle,
    required this.amp,
    required this.glow,
    required this.flicker,
    required this.core,
    required this.edge,
    required this.halo,
    required this.additive,
  });

  final double phase, angle, amp, glow;
  final double? flicker;
  final Color core, edge, halo;

  /// Dark mode adds light (glow); light mode paints normally.
  final bool additive;

  static const _tilt = 0.35;

  /// Smooth pseudo-noise over the sphere: travelling waves at a few scales.
  /// Low frequencies make the big lobes, higher ones the ragged flame tips.
  double _wave(double x, double y, double z) {
    var v =
        math.sin(1.9 * x + phase * 1.1) * math.cos(1.6 * y - phase * 0.9) +
        math.sin(2.4 * z + 1.3 * y + phase * 0.7) * 0.8 +
        math.sin(4.6 * (x - z) + phase * 1.7) * 0.45 +
        math.sin(7.0 * y + 3.0 * x - phase * 2.3) * 0.25;
    final f = flicker;
    if (f != null) v += math.sin(10.0 * y + 4.0 * z + f * 14.0) * 0.3;
    return v / 2.5; // roughly -1..1
  }

  /// Radius multiplier at an object-space point: lobes push outward far
  /// more than inward, so edges flare like fire.
  double _lift(double x, double y, double z, double flare) {
    final w = _wave(x, y, z);
    return 1 + amp * (w > 0 ? w * flare : w * 0.35);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = size.shortestSide * 0.29;
    final cosA = math.cos(angle), sinA = math.sin(angle);
    final cosT = math.cos(_tilt), sinT = math.sin(_tilt);
    final blend = additive ? BlendMode.plus : BlendMode.srcOver;

    // 1. Halo behind everything.
    canvas.drawCircle(
      c,
      radius * 1.3,
      Paint()
        ..color = halo.withValues(
          alpha: ((additive ? 0.16 : 0.2) + glow * 0.22).clamp(0.0, 0.5),
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.5),
    );

    // 2. The body: the deformed outline as one filled, softly lit shape, so
    //    the particles sit on a surface instead of floating apart.
    final outline = Path();
    const steps = 72;
    for (var k = 0; k <= steps; k++) {
      final th = k / steps * math.pi * 2;
      final vx = math.cos(th), vy = math.sin(th);
      // View-space rim point -> object space (inverse tilt, then spin).
      final y0 = vy * cosT;
      final z1 = -vy * sinT;
      final x0 = vx * cosA - z1 * sinA;
      final z0 = vx * sinA + z1 * cosA;
      final r = radius * _lift(x0, y0, z0, 1.0);
      final p = c + Offset(vx * r, vy * r);
      k == 0 ? outline.moveTo(p.dx, p.dy) : outline.lineTo(p.dx, p.dy);
    }
    outline.close();
    final bodyRect = Rect.fromCircle(
      center: c - Offset(radius * 0.25, radius * 0.3),
      radius: radius * 1.5,
    );
    if (additive) {
      canvas.drawPath(
        outline,
        Paint()
          ..blendMode = blend
          ..shader = RadialGradient(
            colors: [
              core.withValues(alpha: 0.30),
              edge.withValues(alpha: 0.22),
              edge.withValues(alpha: 0.10),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(bodyRect),
      );
    } else {
      // Light page: a soft shadow, then a solid navy glass body lit from the
      // top left, so the weave below has something dark to glow against.
      canvas.drawPath(
        outline.shift(Offset(0, radius * 0.14)),
        Paint()
          ..color = AppColors.heroNavy.withValues(alpha: 0.22)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.18),
      );
      canvas.drawPath(
        outline,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.1, -0.15),
            colors: const [
              Color(0xFF3A5FC4),
              AppColors.primaryDeep,
              AppColors.heroNavy,
              Color(0xFF0A1636),
            ],
            stops: const [0, 0.35, 0.7, 1],
          ).createShader(bodyRect),
      );
    }
    // Lit rim.
    canvas.drawPath(
      outline,
      Paint()
        ..blendMode = blend
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = (additive ? core : _glowCore).withValues(
          alpha: (additive ? 0.35 : 0.16) * (0.6 + glow),
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3),
    );

    // 3. The weave: particles on latitude rings, dense enough that each ring
    //    reads as a glowing thread. Bucketed by depth for shading.
    for (final (i, (scale, flare, alpha, rings)) in _shells.indexed) {
      // On a light page the body shell sits on the navy glass and glows like
      // the dark theme; the outer flares are drawn as navy wisps on the page.
      final glowShell = additive || i == 0;
      final shellBlend = glowShell ? BlendMode.plus : BlendMode.srcOver;
      final shellCore = additive || i != 0 ? core : _glowCore;
      final shellEdge = additive || i != 0 ? edge : _glowEdge;
      final pts = List.generate(_buckets, (_) => <double>[]);
      for (var j = 1; j < rings; j++) {
        final lat = -math.pi / 2 + j / rings * math.pi;
        final y0 = math.sin(lat), rr = math.cos(lat);
        final n = math.max(10, (rr * 110 * scale).round());
        final offset = j * 0.37; // stagger so rings don't line up in columns
        for (var k = 0; k < n; k++) {
          final th = offset + k / n * math.pi * 2;
          final x0 = rr * math.cos(th), z0 = rr * math.sin(th);
          // Spin around Y, then tilt towards the viewer.
          final x1 = x0 * cosA + z0 * sinA;
          final zr = -x0 * sinA + z0 * cosA;
          final y2 = y0 * cosT - zr * sinT;
          final z2 = y0 * sinT + zr * cosT;
          final r = radius * scale * _lift(x0, y0, z0, flare);
          final depth = (z2 + 1) / 2; // 0 back .. 1 front
          final b = (depth * _buckets).floor().clamp(0, _buckets - 1);
          pts[b]
            ..add(c.dx + x1 * r)
            ..add(c.dy + y2 * r);
        }
      }
      for (var b = 0; b < _buckets; b++) {
        if (pts[b].isEmpty) continue;
        final depth = (b + 0.5) / _buckets;
        canvas.drawRawPoints(
          PointMode.points,
          Float32List.fromList(pts[b]),
          Paint()
            ..blendMode = shellBlend
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.1 + depth * 1.7
            ..color = Color.lerp(shellEdge, shellCore, depth)!.withValues(
              alpha: (alpha * (0.15 + depth * 0.85) * (glowShell ? 0.75 : 1))
                  .clamp(0.0, 1.0),
            ),
        );
      }
    }

    // 4. A luminous core shining through the front.
    final coreGlow = additive ? core : _glowCore;
    canvas.drawCircle(
      c,
      radius * 0.8,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            coreGlow.withValues(alpha: (additive ? 0.30 : 0.24) * (0.6 + glow)),
            coreGlow.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: radius * 0.8)),
    );

    // 5. Light page: a soft glass highlight at the top left.
    if (!additive) {
      final hl = c - Offset(radius * 0.38, radius * 0.45);
      canvas.drawOval(
        Rect.fromCenter(center: hl, width: radius * 0.7, height: radius * 0.4),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.16)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.1),
      );
    }
  }

  /// Weave colours used on the navy glass body in the light theme.
  static const _glowCore = Color(0xFFE3ECFF);
  static const _glowEdge = Color(0xFF6E92E6);

  @override
  bool shouldRepaint(_OrbPainter old) => true;
}
