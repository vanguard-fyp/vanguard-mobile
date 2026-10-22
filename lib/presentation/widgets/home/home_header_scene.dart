import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// The illustrated band behind the home header: soft sky, a far town skyline,
/// nearer kampung houses on stilts, and calm flood water along a curved
/// bottom edge that melts into the page. Drawn in the home palette's blues
/// (with a dark-mode set), so it reads as part of the app, not a picture
/// pasted on top.
class HomeHeaderScene extends StatelessWidget {
  const HomeHeaderScene({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _ScenePainter(
          layers: palette.scene,
          page: palette.background,
          cloud: palette.surface,
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.layers,
    required this.page,
    required this.cloud,
  });

  final List<Color> layers; // sky, far, near, water
  final Color page;
  final Color cloud;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // Sky: fades into the page colour so there is no hard top edge.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [layers[0], Color.lerp(layers[0], page, 0.4)!],
        ).createShader(Offset.zero & size),
    );

    // Soft clouds.
    final cloudPaint = Paint()..color = cloud.withValues(alpha: 0.55);
    void puff(double cx, double cy, double r) {
      canvas
        ..drawCircle(Offset(cx, cy), r, cloudPaint)
        ..drawCircle(Offset(cx + r * 0.9, cy + r * 0.25), r * 0.75, cloudPaint)
        ..drawCircle(Offset(cx - r * 0.9, cy + r * 0.3), r * 0.65, cloudPaint);
    }

    puff(w * 0.75, h * 0.30, 13);
    puff(w * 0.55, h * 0.24, 10);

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
    canvas.drawPath(far, Paint()..color = layers[1]);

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
    }

    final baseY = h * 0.72;
    house(w * 0.10, baseY, 34, 18);
    house(w * 0.27, baseY + 3, 28, 15);
    house(w * 0.66, baseY + 2, 30, 16);
    house(w * 0.86, baseY - 1, 38, 20);
    // A palm, for place.
    final trunk = Paint()
      ..color = layers[2]
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final palmX = w * 0.45;
    canvas.drawLine(
      Offset(palmX, baseY + 6),
      Offset(palmX + 4, baseY - 30),
      trunk,
    );
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + (i - 2) * 0.55;
      final tip = Offset(
        palmX + 4 + math.cos(a) * 18,
        baseY - 30 + math.sin(a) * 12 + 8,
      );
      canvas.drawLine(Offset(palmX + 4, baseY - 30), tip, trunk);
    }

    // Flood water with a curved, wavy surface: the band the page flows out of.
    final waterTop = h * 0.77;
    Path wave(double top, double amp, double phase) {
      final p = Path()..moveTo(0, top);
      for (double px = 0; px <= w; px += 6) {
        p.lineTo(px, top + amp * math.sin(px / w * math.pi * 3 + phase));
      }
      return p
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
    }

    canvas.drawPath(wave(waterTop, 4, 0), Paint()..color = layers[3]);
    canvas.drawPath(
      wave(waterTop + 9, 3, 1.4),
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
      old.layers != layers || old.page != page || old.cloud != cloud;
}
