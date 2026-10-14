import 'package:flutter/material.dart';

/// Mic toggle button for the voice call screen.
///
/// Tapping toggles between muted and unmuted (open-talk).
/// The mic starts UNMUTED when the call connects — [isSpeaking] is true by
/// default. Tapping once mutes the local audio; tapping again unmutes it.
///
/// Push-to-talk (long press) was removed: holding a button while reporting
/// an emergency is impractical and was the main reason callers couldn't hear
/// each other (they never held it long enough, or forgot to).
class MicButton extends StatefulWidget {
  final ThemeData theme;

  /// True when the local mic is active (unmuted). Driven by VoiceCallCubit.
  final bool isSpeaking;

  /// Called when the user taps to UNMUTE.
  final VoidCallback onStart;

  /// Called when the user taps to MUTE.
  final VoidCallback onStop;

  const MicButton({
    super.key,
    required this.theme,
    required this.isSpeaking,
    required this.onStart,
    required this.onStop,
  });

  @override
  State<MicButton> createState() => MicButtonState();
}

class MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    // Start pulsing immediately if the mic is already active on mount.
    if (widget.isSpeaking) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSpeaking != oldWidget.isSpeaking) {
      widget.isSpeaking
          ? _controller.repeat(reverse: true)
          : _controller.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.isSpeaking) {
      widget.onStop();
    } else {
      widget.onStart();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMuted = !widget.isSpeaking;
    final activeColor = widget.theme.colorScheme.primary;
    final mutedColor = widget.theme.colorScheme.outline;

    final color = isMuted ? mutedColor : activeColor;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _handleTap,
          child: ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.08).animate(
              CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
            ),
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: isMuted ? 0.2 : 0.45),
                    blurRadius: 30,
                    spreadRadius: 6,
                  ),
                ],
              ),
              child: Icon(
                isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                size: 70,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          isMuted ? 'Tap to unmute' : 'Tap to mute',
          style: widget.theme.textTheme.bodySmall?.copyWith(
            color: widget.theme.hintColor,
          ),
        ),
      ],
    );
  }
}
