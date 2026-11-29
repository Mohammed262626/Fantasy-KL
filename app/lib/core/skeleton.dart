import 'package:flutter/material.dart';

import 'theme.dart';

/// Building blocks for loading placeholders.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: K.row,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class SkeletonLine extends StatelessWidget {
  const SkeletonLine({super.key, this.width = double.infinity, this.height = 10});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: K.row,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
  }
}

class SkeletonCircle extends StatelessWidget {
  const SkeletonCircle({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(color: K.row, shape: BoxShape.circle),
    );
  }
}

/// Adds a shimmer sweep to a skeleton subtree.
///
/// - one controller for the whole page
/// - disabled when the OS asks for reduced motion
/// - fades in over 150 ms so fast loads don't flash
class KamsaSkeleton extends StatefulWidget {
  const KamsaSkeleton({super.key, required this.child});

  final Widget child;

  @override
  State<KamsaSkeleton> createState() => _KamsaSkeletonState();
}

class _KamsaSkeletonState extends State<KamsaSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    // No animation at all when the OS asks for reduced motion.
    if (reduceMotion) {
      _shimmer.stop();
      return widget.child;
    }
    if (!_shimmer.isAnimating) _shimmer.repeat();

    final shimmerChild = AnimatedBuilder(
      animation: _shimmer,
      builder: (context, inner) {
        final t = _shimmer.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-2.0 + 4.0 * t, 0),
            end: Alignment(-1.0 + 4.0 * t, 0),
            colors: const [K.row, Color(0xFF1B2E4D), K.row],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(bounds),
          child: inner,
        );
      },
      child: widget.child,
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 150),
      builder: (context, opacity, c) => Opacity(opacity: opacity, child: c),
      child: shimmerChild,
    );
  }
}