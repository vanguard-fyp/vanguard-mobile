import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The home screen hero: a prominent, calm-but-urgent SOS card.
///
/// A tap nudges the user to hold (prevents accidental activation); a long-press
/// activates the emergency flow via [onActivate]. Concentric rings pulse gently
/// around the button so it reads as "live" without being alarming.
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E2430) : Colors.white;
    final borderColor = isDark ? const Color(0xFF4A2020) : const Color(0xFFFFE4E6);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Semantics(
      label: 'Emergency SOS',
      hint: 'Press and hold to alert your contacts and get help',
      button: true,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.08 : 0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () {
              HapticFeedback.selectionClick();
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Press and hold the SOS button to activate emergency broadcast.'),
                  ),
                );
            },
            onLongPress: () {
              HapticFeedback.heavyImpact();
              widget.onActivate();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF1F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFECDD3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFFE11D48),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'EMERGENCY SOS',
                                    style: TextStyle(
                                      color: Color(0xFFBE123C),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Need Help Fast?',
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 20,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Hold the button to alert emergency contacts & dispatch responders.',
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _PulsingSosButton(controller: _controller),
                ],
              ),
            ),
          ),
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
    const size = 96.0;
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
          width: 66,
          height: 66,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF43F5E), Color(0xFFBE123C)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFE11D48).withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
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
    final scale = 0.68 + t * 0.32;
    final opacity = (1.0 - t) * 0.6;
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Container(
        width: 96 * scale,
        height: 96 * scale,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0xFFE11D48).withValues(alpha: 0.5),
            width: 2,
          ),
        ),
      ),
    );
  }
}
