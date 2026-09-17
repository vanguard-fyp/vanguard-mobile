import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// A single shimmering placeholder block used to compose skeleton loaders.
///
/// Wrap several of these inside a [SkeletonShimmer] so they pulse together
/// with one shared animation controller, which keeps the effect cheap.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 6,
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double height;
  final double radius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: shape == BoxShape.circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: palette.accentSoft,
        shape: shape,
        borderRadius:
            shape == BoxShape.circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Wraps [child] in a gentle opacity pulse. Give it a subtree of
/// [SkeletonBox]es so the whole placeholder breathes with one controller.
class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Opacity(
        opacity: 0.35 + (_controller.value * 0.4),
        child: child,
      ),
      child: widget.child,
    );
  }
}
