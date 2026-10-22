import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// The home screen hero: a deep navy card with the red SOS button.
///
/// Navy is the brand's deepest tone, so the only red on the screen (the SOS
/// button) stands out instantly. A tap nudges the user to hold (prevents
/// accidental activation); a long-press activates the emergency flow via
/// [onActivate]. Rings pulse gently around the button so it reads as "live".
class SosHeroCard extends StatefulWidget {
  const SosHeroCard({super.key, required this.onActivate});

  /// Called on a deliberate long-press. Wire this to the SOS action sheet.
  final VoidCallback onActivate;

  @override
  State<SosHeroCard> createState() => _SosHeroCardState();
}

class _SosHeroCardState extends State<SosHeroCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Semantics(
      label: 'Emergency SOS',
      hint: 'Press and hold to alert your contacts and get help',
      button: true,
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
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          'Press and hold the SOS button to activate emergency broadcast.',
                        ),
                      ),
                    );
                },
                onLongPress: () {
                  HapticFeedback.heavyImpact();
                  widget.onActivate();
                },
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
                            Text(
                              'Hold the SOS button to alert your contacts and responders.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      _PulsingSosButton(controller: _controller),
                    ],
                  ),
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
  const _PulsingSosButton({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    const size = 100.0;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              _ring(controller.value),
              _ring((controller.value + 0.5) % 1.0),
              child!,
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
