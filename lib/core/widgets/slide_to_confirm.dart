import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/springs.dart';

/// Slide-to-confirm track (used for SOS). Velocity-aware: a quick fling past
/// 60% also confirms. Springs back otherwise.
///
/// When accessible navigation is on, a plain long-press button is shown
/// instead so screen-reader users can trigger it reliably.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.color = const Color(0xFFFF3B30),
    this.icon = Icons.sos_rounded,
  });

  final String label;
  final Future<void> Function() onConfirmed;
  final Color color;
  final IconData icon;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  static const _thumb = 56.0;
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  double _max = 1;
  bool _done = false;
  int _lastQuarter = 0;

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    if (_done) return;
    _x.value = (_x.value + d.delta.dx).clamp(0.0, _max);
    final q = (_x.value / _max * 4).floor();
    if (q != _lastQuarter) {
      _lastQuarter = q;
      HapticFeedback.selectionClick();
    }
  }

  Future<void> _end(DragEndDetails d) async {
    if (_done) return;
    final v = d.velocity.pixelsPerSecond.dx;
    final spring = Springs.of(context, Springs.snappy);
    if (_x.value > _max * 0.85 || (_x.value > _max * 0.6 && v > 700)) {
      setState(() => _done = true);
      HapticFeedback.heavyImpact();
      await _x.animateWith(SpringSimulation(spring, _x.value, _max, v));
      try {
        await widget.onConfirmed();
      } finally {
        if (mounted) {
          setState(() => _done = false);
          _x.animateWith(SpringSimulation(spring, _x.value, 0, 0));
        }
      }
    } else {
      _x.animateWith(SpringSimulation(spring, _x.value, 0, v));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).accessibleNavigation) {
      return SizedBox(
        height: 60,
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: widget.color),
          onPressed: null,
          onLongPress: () async {
            HapticFeedback.heavyImpact();
            await widget.onConfirmed();
          },
          icon: Icon(widget.icon),
          label: Text('Long-press: ${widget.label}'),
        ),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      _max = c.maxWidth - _thumb - 8;
      return Container(
        height: _thumb + 8,
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(40),
        ),
        child: AnimatedBuilder(
          animation: _x,
          builder: (context, _) {
            final p = (_x.value / _max).clamp(0.0, 1.0);
            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: Center(
                    child: Opacity(
                      opacity: 1 - p,
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          color: widget.color,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 4 + _x.value,
                  child: GestureDetector(
                    onHorizontalDragUpdate: _update,
                    onHorizontalDragEnd: _end,
                    child: Semantics(
                      label: widget.label,
                      slider: true,
                      child: Container(
                        width: _thumb,
                        height: _thumb,
                        decoration: BoxDecoration(
                          color: widget.color,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: widget.color.withValues(alpha: 0.4),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: _done
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white),
                              )
                            : Icon(widget.icon, color: Colors.white, size: 30),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    });
  }
}
