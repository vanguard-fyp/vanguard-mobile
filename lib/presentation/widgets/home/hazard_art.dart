import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Navy artwork for a hazard, used where there is no photo (safety tips,
/// incidents without uploaded media). Same hero navy everywhere, with a faint
/// tint and a decoration that belongs to the hazard (waves for floods, a
/// fault line for earthquakes, embers for fire, ...), plus the hazard icon.
class HazardArt extends StatelessWidget {
  const HazardArt({
    super.key,
    required this.hazard,
    required this.icon,
    this.iconSize = 32,
    this.iconAlignment = Alignment.center,
    this.iconPadding = EdgeInsets.zero,
  });

  /// Hazard name or type, e.g. "Flash Flood", "Landslide".
  final String hazard;
  final IconData icon;
  final double iconSize;

  /// Where the icon sits; heroes with text on top move it out of the way.
  final AlignmentGeometry iconAlignment;
  final EdgeInsetsGeometry iconPadding;

  static _Kind _kindOf(String hazard) {
    final h = hazard.toLowerCase();
    if (h.contains('flood')) {
      return h.contains('flash') ? _Kind.flash : _Kind.flood;
    }
    if (h.contains('landslide')) return _Kind.landslide;
    if (h.contains('haze') || h.contains('smoke')) return _Kind.haze;
    if (h.contains('fire')) return _Kind.fire;
    if (h.contains('thunder') ||
        h.contains('storm') ||
        h.contains('lightning')) {
      return _Kind.storm;
    }
    if (h.contains('wind') || h.contains('cyclone')) return _Kind.wind;
    if (h.contains('earthquake') || h.contains('quake')) return _Kind.quake;
    return _Kind.other;
  }

  // A faint hue on top of the navy, so tiles differ without leaving the
  // palette (blue water, earthy slope, grey haze, warm fire ...).
  static const _tints = {
    _Kind.flood: Color(0xFF3D7BD9),
    _Kind.flash: Color(0xFF3D7BD9),
    _Kind.landslide: Color(0xFF8A6A3D),
    _Kind.haze: Color(0xFF8A93A6),
    _Kind.fire: Color(0xFFC0563E),
    _Kind.storm: Color(0xFF5B5FC7),
    _Kind.wind: Color(0xFF3F9AA8),
    _Kind.quake: Color(0xFF9A7A4F),
    _Kind.other: Color(0xFF3D7BD9),
  };

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final kind = _kindOf(hazard);
    final tint = _tints[kind]!;
    final colors = [
      Color.lerp(palette.hero.first, tint, 0.10)!,
      Color.lerp(palette.hero.last, tint, 0.18)!,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: CustomPaint(
        painter: _HazardPainter(kind),
        child: Padding(
          padding: iconPadding,
          child: Align(
            alignment: iconAlignment,
            child: Icon(icon, color: Colors.white, size: iconSize),
          ),
        ),
      ),
    );
  }
}

enum _Kind { flood, flash, landslide, haze, fire, storm, wind, quake, other }

class _HazardPainter extends CustomPainter {
  _HazardPainter(this.kind);

  final _Kind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.10);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    void waves(double top, int count) {
      for (var k = 0; k < count; k++) {
        final y0 = top + k * 9;
        final p = Path()..moveTo(0, y0);
        for (double x = 0; x <= w; x += 4) {
          p.lineTo(x, y0 + 4 * math.sin(x / w * math.pi * 2.5 + k));
        }
        p
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(p, fill);
      }
    }

    void rain(int n) {
      for (var i = 0; i < n; i++) {
        final x = (i * 17.0 + 6) % w;
        final y = (i * 23.0) % (h * 0.55);
        canvas.drawLine(Offset(x, y), Offset(x - 5, y + 11), line);
      }
    }

    switch (kind) {
      case _Kind.flood:
        waves(h * 0.66, 2);
      case _Kind.flash:
        rain(7);
        waves(h * 0.70, 2);
      case _Kind.landslide:
        final slope = Path()
          ..moveTo(0, h * 0.45)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(slope, fill);
        for (final (fx, fy, r) in [
          (0.55, 0.80, 4.0),
          (0.70, 0.88, 3.0),
          (0.40, 0.72, 3.0),
        ]) {
          canvas.drawCircle(Offset(w * fx, h * fy), r, fill);
        }
      case _Kind.haze:
        for (var k = 0; k < 4; k++) {
          final y = h * (0.22 + k * 0.2);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * (k.isEven ? -0.1 : 0.25), y, w * 0.85, 7),
              const Radius.circular(4),
            ),
            fill,
          );
        }
      case _Kind.fire:
        for (var i = 0; i < 10; i++) {
          final x = (i * 19.0 + 9) % w;
          final y = h - (i * 13.0) % (h * 0.8) - 6;
          canvas.drawCircle(Offset(x, y), 1.8 + (i % 3), fill);
        }
      case _Kind.storm:
        rain(8);
        final bolt = Path()
          ..moveTo(w * 0.80, h * 0.06)
          ..lineTo(w * 0.70, h * 0.30)
          ..lineTo(w * 0.78, h * 0.30)
          ..lineTo(w * 0.68, h * 0.52);
        canvas.drawPath(bolt, line..strokeWidth = 2.5);
      case _Kind.wind:
        for (var k = 0; k < 3; k++) {
          final y = h * (0.25 + k * 0.25);
          final p = Path()
            ..moveTo(-4, y)
            ..cubicTo(w * 0.3, y - 8, w * 0.6, y + 8, w * 0.85, y)
            ..arcToPoint(
              Offset(w * 0.85, y - 10),
              radius: const Radius.circular(5),
            );
          canvas.drawPath(p, line);
        }
      case _Kind.quake:
        final crack = Path()..moveTo(w * 0.1, 0);
        var x = w * 0.1;
        for (var i = 1; i <= 6; i++) {
          x += (i.isEven ? 1 : -1) * w * 0.12 + w * 0.06;
          crack.lineTo(x, h * i / 6);
        }
        canvas.drawPath(crack, line..strokeWidth = 2.5);
      case _Kind.other:
        for (final r in [0.25, 0.45]) {
          canvas.drawCircle(
            Offset(w / 2, h / 2),
            math.min(w, h) * r + 14,
            line,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_HazardPainter old) => old.kind != kind;
}

/// Clips a child so its right edge slants ("\\"): the image leans into the
/// content beside it instead of ending in a hard vertical line.
class SlantedRightClip extends CustomClipper<Path> {
  const SlantedRightClip({this.slant = 18});

  final double slant;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width - slant, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(SlantedRightClip old) => old.slant != slant;
}
