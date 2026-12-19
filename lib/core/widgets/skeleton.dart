import 'package:flutter/material.dart';

import '../motion/springs.dart';
import '../theme/app_theme.dart';

/// Shimmering placeholder shaped like the content it stands in for.
/// The shimmer is skipped when the OS asks to reduce motion.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Springs.reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = context.fill;
    final hi = context.isDark ? const Color(0x33FFFFFF) : const Color(0x99FFFFFF);
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (r) {
            final t = _c.value * 2 - 0.5;
            return LinearGradient(
              begin: Alignment(-1 + t * 2, -0.2),
              end: Alignment(1 + t * 2, 0.2),
              colors: [base, hi, base],
              stops: const [0.35, 0.5, 0.65],
            ).createShader(r);
          },
          child: child,
        ),
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 6});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: context.fill,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Placeholder in the shape of a ride card.
class RideCardSkeleton extends StatelessWidget {
  const RideCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Row(children: [
                SkeletonBox(width: 120, height: 18),
                Spacer(),
                SkeletonBox(width: 70, height: 18),
              ]),
              SizedBox(height: 14),
              SkeletonBox(width: 190),
              SizedBox(height: 10),
              SkeletonBox(width: 150),
              SizedBox(height: 14),
              Row(children: [
                SkeletonBox(width: 28, height: 28, radius: 14),
                SizedBox(width: 8),
                SkeletonBox(width: 130),
                Spacer(),
                SkeletonBox(width: 44),
              ]),
            ],
          ),
        ),
      );
}

/// A list of ride-card placeholders.
class RideListSkeleton extends StatelessWidget {
  const RideListSkeleton({super.key, this.count = 4, this.controller, this.padding});
  final int count;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView.separated(
          controller: controller,
          physics: const NeverScrollableScrollPhysics(),
          padding: padding ?? const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, _) => const RideCardSkeleton(),
        ),
      );
}

/// Placeholder rows for grouped lists (history, alerts…).
class RowsSkeleton extends StatelessWidget {
  const RowsSkeleton({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Column(
              children: [
                for (var i = 0; i < count; i++)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      SkeletonBox(width: 32, height: 32, radius: 8),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 160),
                            SizedBox(height: 6),
                            SkeletonBox(width: 100, height: 11),
                          ],
                        ),
                      ),
                      SkeletonBox(width: 50),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      );
}
