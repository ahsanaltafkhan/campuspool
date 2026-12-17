import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../motion/springs.dart';

/// Frosted "Liquid Glass" surface: backdrop blur + saturation boost + tint,
/// a hairline border and a crisp 1px specular highlight along the top edge.
///
/// Use selectively (floating map controls, the ride-sheet header, the boarding
/// PIN card) — never on every item of a long list: each instance is a
/// separate backdrop-filter pass.
///
/// Accessibility: when the OS requests accessible navigation / high contrast,
/// the surface becomes an opaque, high-contrast card with no blur. When
/// animations are disabled, the press "squish" is skipped.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.padding = EdgeInsets.zero,
    this.blur = 22,
    this.saturation = 1.6,
    this.tint,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final double saturation;
  final Color? tint;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press =
      AnimationController.unbounded(vsync: this, value: 1);

  void _animateTo(double target) {
    if (Springs.reduceMotion(context)) {
      _press.value = 1;
      return;
    }
    _press.animateWith(SpringSimulation(
      Springs.bouncy,
      _press.value,
      target,
      _press.velocity,
    ));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  static List<double> _saturationMatrix(double s) {
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final sr = (1 - s) * lr, sg = (1 - s) * lg, sb = (1 - s) * lb;
    return <double>[
      sr + s, sg, sb, 0, 0, //
      sr, sg + s, sb, 0, 0, //
      sr, sg, sb + s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accessible = mq.accessibleNavigation || mq.highContrast;

    Widget surface;
    if (accessible) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: widget.borderRadius,
          border: Border.all(
            color: dark ? Colors.white70 : Colors.black87,
            width: 1.5,
          ),
        ),
        child: Padding(padding: widget.padding, child: widget.child),
      );
    } else {
      final tint = widget.tint ??
          (dark
              ? const Color(0xFF1C1C1E).withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.62));
      surface = ClipRRect(
        borderRadius: widget.borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.compose(
            outer: ui.ImageFilter.blur(
              sigmaX: widget.blur,
              sigmaY: widget.blur,
              tileMode: TileMode.mirror,
            ),
            inner: ui.ColorFilter.matrix(_saturationMatrix(widget.saturation)),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: widget.borderRadius,
                    border: Border.all(
                      color: (dark ? Colors.white : Colors.black)
                          .withValues(alpha: dark ? 0.14 : 0.06),
                      width: 0.6,
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: dark ? 0.08 : 0.28),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              // Crisp 1px specular highlight on the top edge.
              Positioned(
                left: widget.borderRadius.topLeft.x * 0.6,
                right: widget.borderRadius.topRight.x * 0.6,
                top: 0,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: dark ? 0.55 : 0.95),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(padding: widget.padding, child: widget.child),
            ],
          ),
        ),
      );
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.4 : 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: surface,
      );
    }

    if (widget.onTap == null) {
      return Semantics(label: widget.semanticLabel, child: surface);
    }
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _animateTo(0.94),
        onTapCancel: () => _animateTo(1),
        onTapUp: (_) => _animateTo(1),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _press,
          builder: (context, child) =>
              Transform.scale(scale: _press.value, child: child),
          child: surface,
        ),
      ),
    );
  }
}

/// Small circular glass button for floating map controls.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: LiquidGlass(
        onTap: onTap,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, size: 22, color: color),
        ),
      ),
    );
  }
}
