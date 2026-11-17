import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// The home screen hero: a deep navy card with the red SOS button.
///
/// Navy is the brand's deepest tone, so the only red on the screen (the SOS
/// button) stands out instantly. Holding fills a ring around the button over
/// [holdDuration]; when it is full the SOS starts via [onActivate] (the
/// countdown that follows can still be cancelled). Letting go early empties
/// the ring and sends nothing. A quick tap
/// opens the options via [onOptions]: send an SOS, or talk to a responder /
/// offer help. Rings pulse gently around the button so it reads as "live".
class SosHeroCard extends StatefulWidget {
  const SosHeroCard({
    super.key,
    required this.onActivate,
    required this.onOptions,
  });

  /// Called on a deliberate long-press: start the SOS countdown.
  final VoidCallback onActivate;

  /// Called on a tap: open the SOS action sheet.
  final VoidCallback onOptions;

  /// How long the user holds before the SOS starts.
  static const holdDuration = Duration(seconds: 1);

  @override
  State<SosHeroCard> createState() => _SosHeroCardState();
}

class _SosHeroCardState extends State<SosHeroCard>
    with TickerProviderStateMixin {
  late final AnimationController _controller;

  /// 0 → 1 while the user holds; the SOS starts at 1.
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: SosHeroCard.holdDuration,
    reverseDuration: const Duration(milliseconds: 220),
  )..addStatusListener(_onHoldStatus);

  /// Released before the ring is this full, a press counts as a tap.
  static const _tapLimit = 0.25;
  bool _fired = false;

  void _onHoldStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _fired) return;
    _fired = true;
    HapticFeedback.heavyImpact();
    widget.onActivate();
    _hold.value = 0;
  }

  void _pressStart() {
    _fired = false;
    HapticFeedback.selectionClick();
    _hold.forward(from: 0);
  }

  void _pressEnd() {
    if (_fired) return;
    final quick = _hold.value < _tapLimit;
    _hold.reverse();
    if (quick) widget.onOptions();
  }

  void _pressCancel() {
    if (!_fired) _hold.reverse();
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Semantics(
      label: 'Emergency SOS',
      hint: 'Press and hold to send an SOS. Tap for more options.',
      button: true,
      onLongPress: widget.onActivate,
      onTap: widget.onOptions,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette.hero,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Quiet range rings behind the button: the card's one graphic.
            Positioned(
              right: -46,
              top: -40,
              child: IgnorePointer(
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                      width: 26,
                    ),
                  ),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _pressStart(),
              onTapUp: (_) => _pressEnd(),
              onTapCancel: _pressCancel,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 14, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.urgencyRedLight,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Emergency SOS',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Need help fast?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          AnimatedBuilder(
                            animation: _hold,
                            builder: (context, _) => Text(
                              _hold.value > 0.08 ? 'Keep holding to send SOS…' : 'Hold to send an SOS. Tap to talk to a responder or offer help.',
                              style: TextStyle(
                                color: Colors.white.withValues(
                                  alpha: _hold.value > 0.08 ? 0.95 : 0.72,
                                ),
                                fontSize: 13,
                                height: 1.4,
                                fontWeight: _hold.value > 0.08
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _PulsingSosButton(controller: _controller, hold: _hold),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The circular "SOS" glyph with two concentric rings that expand and fade.
class _PulsingSosButton extends StatelessWidget {
  const _PulsingSosButton({required this.controller, required this.hold});

  final AnimationController controller;

  /// How full the hold ring is (0 → 1).
  final Animation<double> hold;

  @override
  Widget build(BuildContext context) {
    const size = 100.0;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: Listenable.merge([controller, hold]),
        builder: (context, child) {
          final held = hold.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              // the idle pulse steps aside while the hold ring fills
              Opacity(
                opacity: 1 - held,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    _ring(controller.value),
                    _ring((controller.value + 0.5) % 1.0),
                  ],
                ),
              ),
              if (held > 0)
                CustomPaint(
                  size: const Size.square(size),
                  painter: _HoldRingPainter(held),
                ),
              Transform.scale(scale: 1 - held * 0.06, child: child),
            ],
          );
        },
        child: Container(
          width: 70,
          height: 70,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.urgencyRedLight, AppColors.urgencyRed],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.9),
              width: 3,
            ),
          ),
          child: const Text(
            'SOS',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _ring(double t) {
    // t in [0,1): ring grows from the button edge outward and fades away.
    final scale = 0.70 + t * 0.30;
    final opacity = (1.0 - t) * 0.55;
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Container(
        width: 100 * scale,
        height: 100 * scale,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.urgencyRedLight.withValues(alpha: 0.7),
            width: 2,
          ),
        ),
      ),
    );
  }
}

/// The ring that fills clockwise from the top while the user holds.
class _HoldRingPainter extends CustomPainter {
  _HoldRingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - 6,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_HoldRingPainter old) => old.progress != progress;
}
