import 'package:flutter/material.dart';

class MicButton extends StatefulWidget {
  final ThemeData theme;
  final bool isSpeaking;
  final VoidCallback onStart;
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
  }

  @override
  void didUpdateWidget(covariant MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.isSpeaking ? _controller.repeat(reverse: true) : _controller.stop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isSpeaking
        ? widget.theme.colorScheme.error
        : widget.theme.colorScheme.primary;

    return GestureDetector(
      onLongPressStart: (_) => widget.onStart(),
      onLongPressEnd: (_) => widget.onStop(),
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
                color: color.withValues(alpha: 0.45),
                blurRadius: 30,
                spreadRadius: 6,
              ),
            ],
          ),
          child: const Icon(Icons.mic_rounded, size: 70, color: Colors.white),
        ),
      ),
    );
  }
}
