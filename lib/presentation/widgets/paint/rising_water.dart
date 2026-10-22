import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A calm water layer along the bottom of the screen; its [height] eases to
/// each new value (e.g. rising as the user moves through a flow). Two soft
/// wave layers drift slowly; with animations disabled in the OS (reduce
/// motion) the surface stays still.
class RisingWater extends StatefulWidget {
  const RisingWater({super.key, required this.height, required this.color});

  final double height;
  final Color color;

  @override
  State<RisingWater> createState() => _RisingWaterState();
}

class _RisingWaterState extends State<RisingWater>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.height),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, height, _) => SizedBox(
          height: height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _drift,
            builder: (context, _) => CustomPaint(
              painter: _WaterPainter(
                phase: _drift.value * 2 * math.pi,
                color: widget.color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterPainter extends CustomPainter {
  _WaterPainter({required this.phase, required this.color});

  final double phase;
  final Color color;

  Path _wave(Size size, double amplitude, double length, double shift) {
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 4) {
      final y =
          amplitude +
          amplitude * math.sin((x / size.width) * 2 * math.pi * length + shift);
      path.lineTo(x, y);
    }
    return path
      ..lineTo(size.width, size.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Back layer: lighter, longer swell, drifting one way.
    canvas.drawPath(
      _wave(size, 10, 1.1, phase),
      Paint()..color = color.withValues(alpha: color.a * 0.55),
    );
    // Front layer: slightly lower, drifting the other way.
    canvas.save();
    canvas.translate(0, 8);
    canvas.drawPath(
      _wave(size, 8, 1.6, -phase + math.pi / 3),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaterPainter old) =>
      old.phase != phase || old.color != color;
}
