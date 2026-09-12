import 'package:flutter/material.dart';

class PulseLoader extends StatefulWidget {
  final Color color;

  const PulseLoader({super.key, required this.color});

  @override
  State<PulseLoader> createState() => PulseLoaderState();
}

class PulseLoaderState extends State<PulseLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(
        begin: 0.9,
        end: 1.1,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: CircleAvatar(
        radius: 28,
        backgroundColor: widget.color.withValues(alpha: 0.15),
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation(widget.color),
          strokeWidth: 3,
        ),
      ),
    );
  }
}
