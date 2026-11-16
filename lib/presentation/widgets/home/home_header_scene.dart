import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/home/weather.dart';

/// The illustrated band behind the home header: sky, a far town skyline,
/// nearer kampung houses on stilts, and flood water along a curved bottom
/// edge that melts into the page. Drawn in the home palette's blues (with a
/// dark-mode set), so it reads as part of the app.
///
/// The sky follows [weather] at the user's place: sun or moon when clear,
/// more and greyer clouds when overcast or when rain is forecast soon, falling
/// rain, lightning in a thunderstorm, drifting fog. Without weather it shows
/// the calm scene.
class HomeHeaderScene extends StatefulWidget {
  const HomeHeaderScene({super.key, required this.height, this.weather});

  final double height;
  final WeatherInfo? weather;

  @override
  State<HomeHeaderScene> createState() => _HomeHeaderSceneState();
}

class _HomeHeaderSceneState extends State<HomeHeaderScene>
    with SingleTickerProviderStateMixin {
  /// One slow loop; every motion in the scene repeats a whole number of times
  /// inside it, so the loop point is invisible.
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final weather = widget.weather;
    final mood = weather?.mood ?? SkyMood.clear;
    return Semantics(
      label: weather == null ? null : 'Sky: ${weather.condition}',
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: _ScenePainter(
              loop: _loop,
              layers: palette.scene,
              page: palette.background,
              cloud: palette.surface,
              dark: Theme.of(context).brightness == Brightness.dark,
              mood: mood,
              rainSoon: weather?.rainSoon ?? false,
              isDay: weather?.isDay ?? true,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.loop,
    required this.layers,
    required this.page,
    required this.cloud,
    required this.dark,
    required this.mood,
    required this.rainSoon,
    required this.isDay,
  }) : super(repaint: loop);

  final Animation<double> loop;
  final List<Color> layers; // sky, far, near, water
  final Color page;
  final Color cloud;
  final bool dark;
  final SkyMood mood;
  final bool rainSoon;
  final bool isDay;

  static double _rand(int i, int salt) {
    final v = math.sin(i * 127.1 + salt * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// How heavy the sky is, 0 (clear) to 1 (thunderstorm).
  double get _gloom => switch (mood) {
    SkyMood.clear => rainSoon ? 0.3 : 0,
    SkyMood.cloudy => rainSoon ? 0.4 : 0.25,
    SkyMood.fog => 0.3,
    SkyMood.rain => 0.55,
    SkyMood.storm => 0.85,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = loop.value; // 0..1 over the loop
    final wet = mood == SkyMood.rain || mood == SkyMood.storm;
    final grey = dark ? const Color(0xFF0E1628) : const Color(0xFFAEBBD0);
    final sky = Color.lerp(layers[0], grey, _gloom * 0.7)!;

    // Sky: fades into the page colour so there is no hard top edge.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky, Color.lerp(sky, page, 0.4)!],
        ).createShader(Offset.zero & size),
    );

    // Sun by day, moon and stars by night, when the sky is open enough.
    if (_gloom < 0.5 && mood != SkyMood.fog) {
      final orb = Offset(w * 0.80, h * 0.40);
      final fade = 1 - _gloom * 1.6;
      if (isDay) {
        const warm = Color(0xFFFFD98A);
        final pulse = 1 + 0.06 * math.sin(t * math.pi * 2 * 6);
        for (final (r, a) in [(34.0, 0.10), (25.0, 0.16)]) {
          canvas.drawCircle(
            orb,
            r * pulse,
            Paint()..color = warm.withValues(alpha: a * fade),
          );
        }
        canvas.drawCircle(
          orb,
          15,
          Paint()..color = warm.withValues(alpha: 0.95 * fade),
        );
      } else {
        final moon = (dark ? Colors.white : cloud).withValues(
          alpha: 0.9 * fade,
        );
        canvas
          ..drawCircle(orb, 13, Paint()..color = moon)
          ..drawCircle(orb + const Offset(6, -4), 11, Paint()..color = sky);
        for (var i = 0; i < 9; i++) {
          final twinkle =
              0.35 +
              0.65 * (0.5 + 0.5 * math.sin(t * math.pi * 2 * 12 + i * 2.1));
          canvas.drawCircle(
            Offset(
              w * (0.08 + _rand(i, 1) * 0.84),
              h * (0.10 + _rand(i, 2) * 0.32),
            ),
            0.8 + _rand(i, 3) * 0.9,
            Paint()
              ..color = (dark ? Colors.white : layers[3]).withValues(
                alpha: twinkle * fade * 0.9,
              ),
          );
        }
      }
    }

    // Clouds: more of them, greyer and lower, as the weather turns.
    final cloudCount = 2 + (_gloom * 5).round();
    final cloudColor = Color.lerp(
      cloud,
      dark ? const Color(0xFF3A4A68) : const Color(0xFF8E9DB8),
      _gloom * 0.8,
    )!.withValues(alpha: 0.55 + _gloom * 0.3);
    final cloudPaint = Paint()..color = cloudColor;
    final span = w + 120;
    for (var i = 0; i < cloudCount; i++) {
      // each cloud crosses the scene a whole number of times per loop
      final laps = 1 + (i % 2);
      final cx = ((_rand(i, 4) + t * laps) % 1) * span - 60;
      final cy = h * (0.20 + _rand(i, 5) * 0.20);
      final r = 9 + _rand(i, 6) * 7 + _gloom * 5;
      canvas
        ..drawCircle(Offset(cx, cy), r, cloudPaint)
        ..drawCircle(Offset(cx + r * 0.9, cy + r * 0.25), r * 0.75, cloudPaint)
        ..drawCircle(Offset(cx - r * 0.9, cy + r * 0.3), r * 0.65, cloudPaint);
      if (_gloom > 0.4) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(cx - r * 1.5, cy + r * 0.2, cx + r * 1.6, cy + r),
            Radius.circular(r * 0.4),
          ),
          cloudPaint,
        );
      }
    }

    // Lightning: a bolt and a brief flash, a few times a loop.
    if (mood == SkyMood.storm) {
      final beat = t * 12;
      final phase = beat - beat.floorToDouble();
      final strike = phase < 0.012 || (phase > 0.022 && phase < 0.03);
      if (strike) {
        final n = beat.floor();
        final bx = w * (0.15 + _rand(n, 7) * 0.7);
        final bolt = Path()..moveTo(bx, h * 0.26);
        var x = bx;
        for (var s = 1; s <= 4; s++) {
          x += (_rand(n * 5 + s, 8) - 0.5) * 22;
          bolt.lineTo(x, h * (0.26 + s * 0.09));
        }
        canvas
          ..drawRect(
            Offset.zero & size,
            Paint()..color = Colors.white.withValues(alpha: dark ? 0.14 : 0.35),
          )
          ..drawPath(
            bolt,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..strokeJoin = StrokeJoin.round,
          );
      }
    }

    // Far skyline: town blocks and towers.
    final far = Path()..moveTo(0, h * 0.66);
    final blocks = <(double, double)>[
      (0.06, 0.56),
      (0.12, 0.50),
      (0.17, 0.58),
      (0.24, 0.47),
      (0.29, 0.54),
      (0.35, 0.50),
      (0.41, 0.57),
      (0.47, 0.44),
      (0.52, 0.52),
      (0.58, 0.56),
      (0.64, 0.46),
      (0.70, 0.53),
      (0.76, 0.49),
      (0.82, 0.57),
      (0.88, 0.48),
      (0.94, 0.53),
      (1.00, 0.58),
    ];
    var x = 0.0;
    for (final (right, top) in blocks) {
      far
        ..lineTo(x * w, top * h)
        ..lineTo(right * w, top * h);
      x = right;
    }
    far
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      far,
      Paint()..color = Color.lerp(layers[1], grey, _gloom * 0.35)!,
    );

    // Fog: soft bands drifting across the town.
    if (mood == SkyMood.fog) {
      for (var i = 0; i < 3; i++) {
        final drift = math.sin(t * math.pi * 2 * (i + 1) + i) * 18;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-30 + drift, h * (0.42 + i * 0.09), w + 60, 13),
            const Radius.circular(8),
          ),
          Paint()..color = cloud.withValues(alpha: 0.42),
        );
      }
    }

    // Near: kampung houses with pitched roofs on stilts.
    final near = Paint()..color = layers[2];
    void house(double cx, double baseY, double bw, double bh) {
      final left = cx - bw / 2;
      final roof = Path()
        ..moveTo(left - bw * 0.12, baseY - bh)
        ..lineTo(cx, baseY - bh - bw * 0.45)
        ..lineTo(left + bw * 1.12, baseY - bh)
        ..close();
      canvas
        ..drawPath(roof, near)
        ..drawRect(Rect.fromLTWH(left, baseY - bh, bw, bh), near);
      // Stilts above the water line.
      final stilt = Paint()
        ..color = layers[2]
        ..strokeWidth = 2;
      for (final sx in [left + 3, cx, left + bw - 3]) {
        canvas.drawLine(Offset(sx, baseY), Offset(sx, baseY + 10), stilt);
      }
      // A lit window at night or under a dark sky.
      if (!isDay || _gloom > 0.5) {
        canvas.drawRect(
          Rect.fromLTWH(cx - 3, baseY - bh * 0.7, 6, 6),
          Paint()..color = const Color(0xFFFFE2A0).withValues(alpha: 0.9),
        );
      }
    }

    final baseY = h * 0.72;
    house(w * 0.10, baseY, 34, 18);
    house(w * 0.27, baseY + 3, 28, 15);
    house(w * 0.66, baseY + 2, 30, 16);
    house(w * 0.86, baseY - 1, 38, 20);
    // A palm, for place; it leans with the wind in a storm.
    final trunk = Paint()
      ..color = layers[2]
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final palmX = w * 0.45;
    final sway =
        (wet ? 3.0 : 1.0) * math.sin(t * math.pi * 2 * (wet ? 24 : 8)) +
        (mood == SkyMood.storm ? 4 : 0);
    final crown = Offset(palmX + 4 + sway, baseY - 30);
    canvas.drawLine(Offset(palmX, baseY + 6), crown, trunk);
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + (i - 2) * 0.55;
      final tip = Offset(
        crown.dx + math.cos(a) * 18 + sway * 0.6,
        crown.dy + math.sin(a) * 12 + 8,
      );
      canvas.drawLine(crown, tip, trunk);
    }

    // Rain: slanted streaks, denser and faster in a storm.
    final waterTop = h * (0.77 - (mood == SkyMood.storm ? 0.02 : 0));
    if (wet) {
      final storm = mood == SkyMood.storm;
      final drops = storm ? 70 : 40;
      final slant = storm ? 7.0 : 3.5;
      final rain = Paint()
        ..color = (dark ? Colors.white : layers[3]).withValues(
          alpha: dark ? 0.32 : 0.75,
        )
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < drops; i++) {
        final falls = (storm ? 70 : 45) + (i % 5) * 5; // whole falls per loop
        final y = ((_rand(i, 9) + t * falls) % 1) * (waterTop + 10) - 10;
        final rx = _rand(i, 10) * (w + 30) - y * slant / 14;
        final len = 7 + _rand(i, 11) * 6;
        canvas.drawLine(
          Offset(rx, y),
          Offset(rx - slant * len / 14, y + len),
          rain,
        );
      }
    }

    // Flood water with a curved, wavy surface: the band the page flows out of.
    // It moves always, and gets choppier in bad weather.
    final amp = 4 + _gloom * 3;
    Path wave(double top, double a, double phase) {
      final p = Path()..moveTo(0, top);
      for (double px = 0; px <= w; px += 6) {
        p.lineTo(px, top + a * math.sin(px / w * math.pi * 3 + phase));
      }
      return p
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
    }

    final flow = t * math.pi * 2 * (wet ? 16 : 6);
    canvas.drawPath(
      wave(waterTop, amp, flow),
      Paint()..color = Color.lerp(layers[3], grey, _gloom * 0.25)!,
    );
    canvas.drawPath(
      wave(waterTop + 9, amp * 0.75, 1.4 - flow * 0.5),
      Paint()..color = Color.lerp(layers[3], page, 0.45)!,
    );

    // Curved bottom edge in the page colour: the scene "melts" into the page.
    final curve = Path()
      ..moveTo(0, h)
      ..lineTo(0, h - 18)
      ..quadraticBezierTo(w / 2, h - 79, w, h - 28)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(curve, Paint()..color = page);
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.layers != layers ||
      old.page != page ||
      old.cloud != cloud ||
      old.dark != dark ||
      old.mood != mood ||
      old.rainSoon != rainSoon ||
      old.isDay != isDay;
}
