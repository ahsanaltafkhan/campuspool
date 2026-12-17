import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/springs.dart';
import 'liquid_glass.dart';

/// A map-style bottom sheet with detents, driven by a real spring simulation
/// and velocity-aware snapping (fling projection, like UISheetPresentation).
///
/// The [header] (drag pill + whatever you pass) is the drag region and sits on
/// a Liquid Glass surface; the [body] scrolls independently. When the body is
/// scrolled to the top, pulling down on it hands the gesture back to the sheet.
class SpringSheet extends StatefulWidget {
  const SpringSheet({
    super.key,
    required this.header,
    required this.bodyBuilder,
    this.detents = const [0.18, 0.5, 0.9],
    this.initialDetent = 1,
  });

  final Widget header;
  final Widget Function(BuildContext context, ScrollController controller)
      bodyBuilder;

  /// Fractions of the available height, ascending.
  final List<double> detents;
  final int initialDetent;

  @override
  State<SpringSheet> createState() => _SpringSheetState();
}

class _SpringSheetState extends State<SpringSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: widget.detents[widget.initialDetent],
  );
  final _scroll = ScrollController();
  double _maxHeight = 1;
  int _lastDetent = 0;

  @override
  void initState() {
    super.initState();
    _lastDetent = widget.initialDetent;
  }

  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final next = _c.value - d.delta.dy / _maxHeight;
    final lo = widget.detents.first, hi = widget.detents.last;
    // Rubber-band beyond the extreme detents.
    if (next > hi) {
      _c.value = hi + (next - hi) * 0.25;
    } else if (next < lo) {
      _c.value = lo - (lo - next) * 0.25;
    } else {
      _c.value = next;
    }
  }

  void _onDragEnd(DragEndDetails d) {
    final velocity = -d.velocity.pixelsPerSecond.dy / _maxHeight; // fraction/s
    final projected = Springs.project(_c.value, velocity);
    var target = widget.detents.first;
    var best = double.infinity;
    for (final det in widget.detents) {
      final dist = (det - projected).abs();
      if (dist < best) {
        best = dist;
        target = det;
      }
    }
    final idx = widget.detents.indexOf(target);
    if (idx != _lastDetent) {
      HapticFeedback.selectionClick();
      _lastDetent = idx;
    }
    _c.animateWith(SpringSimulation(
      Springs.of(context, Springs.snappy),
      _c.value,
      target,
      velocity,
    ));
  }

  void _toggle() {
    final next = (_lastDetent + 1) % widget.detents.length;
    _lastDetent = next;
    HapticFeedback.selectionClick();
    _c.animateWith(SpringSimulation(
      Springs.of(context, Springs.snappy),
      _c.value,
      widget.detents[next],
      0,
    ));
  }

  bool _onScrollNotification(ScrollNotification n) {
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0 &&
        _scroll.hasClients &&
        _scroll.offset <= 0) {
      _onDragUpdate(n.dragDetails!);
    } else if (n is ScrollEndNotification &&
        (_c.value - widget.detents[_lastDetent]).abs() > 0.001) {
      _onDragEnd(DragEndDetails(
          velocity: n.dragDetails?.velocity ?? Velocity.zero));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return LayoutBuilder(builder: (context, constraints) {
      _maxHeight = constraints.maxHeight;
      return AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final h = (_c.value.clamp(0.08, 1.0)) * _maxHeight;
          return Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 30),
                  ],
                ),
                child: Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: _onDragUpdate,
                      onVerticalDragEnd: _onDragEnd,
                      onTap: _toggle,
                      child: LiquidGlass(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(26)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 8),
                            Semantics(
                              label: 'Ride sheet handle. Tap to resize.',
                              button: true,
                              child: Container(
                                width: 38,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: Colors.grey.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                            widget.header,
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _onScrollNotification,
                        child: widget.bodyBuilder(context, _scroll),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    });
  }
}
