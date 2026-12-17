import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/springs.dart';

/// Horizontal swipe-to-dismiss card with velocity-aware commit and a spring
/// return. Swiping past 40% of the width, or flinging faster than
/// 900 px/s, commits; otherwise it springs back.
///
/// Used for request cards (swipe right = accept, left = decline).
class SwipeCard extends StatefulWidget {
  const SwipeCard({
    super.key,
    required this.child,
    this.onSwipeRight,
    this.onSwipeLeft,
    this.rightLabel = 'Accept',
    this.leftLabel = 'Decline',
  });

  final Widget child;
  final Future<void> Function()? onSwipeRight;
  final Future<void> Function()? onSwipeLeft;
  final String rightLabel;
  final String leftLabel;

  @override
  State<SwipeCard> createState() => _SwipeCardState();
}

class _SwipeCardState extends State<SwipeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  double _width = 1;
  bool _passedThreshold = false;

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    var next = _x.value + d.delta.dx;
    if (next > 0 && widget.onSwipeRight == null) next *= 0.3;
    if (next < 0 && widget.onSwipeLeft == null) next *= 0.3;
    _x.value = next;
    final past = _x.value.abs() > _width * 0.4;
    if (past != _passedThreshold) {
      _passedThreshold = past;
      HapticFeedback.selectionClick();
    }
  }

  Future<void> _end(DragEndDetails d) async {
    final v = d.velocity.pixelsPerSecond.dx;
    final commitRight = widget.onSwipeRight != null &&
        (_x.value > _width * 0.4 || v > 900);
    final commitLeft =
        widget.onSwipeLeft != null && (_x.value < -_width * 0.4 || v < -900);
    final spring = Springs.of(context, Springs.snappy);
    if (commitRight || commitLeft) {
      HapticFeedback.mediumImpact();
      final target = (commitRight ? 1 : -1) * _width * 1.2;
      await _x.animateWith(SpringSimulation(spring, _x.value, target, v));
      try {
        await (commitRight ? widget.onSwipeRight! : widget.onSwipeLeft!)();
      } finally {
        if (mounted) {
          _x.animateWith(SpringSimulation(spring, _x.value, 0, 0));
        }
      }
    } else {
      _x.animateWith(SpringSimulation(spring, _x.value, 0, v));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _width = c.maxWidth;
      return GestureDetector(
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        child: AnimatedBuilder(
          animation: _x,
          builder: (context, child) {
            final dx = _x.value;
            final progress = (dx.abs() / (_width * 0.4)).clamp(0.0, 1.0);
            final right = dx > 0;
            return Stack(
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: progress,
                    child: Container(
                      decoration: BoxDecoration(
                        color: right
                            ? const Color(0xFF30D158)
                            : const Color(0xFFFF3B30),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment:
                          right ? Alignment.centerLeft : Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        right ? widget.rightLabel : widget.leftLabel,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.rotate(
                    angle: dx / _width * 0.06,
                    child: child,
                  ),
                ),
              ],
            );
          },
          child: widget.child,
        ),
      );
    });
  }
}
