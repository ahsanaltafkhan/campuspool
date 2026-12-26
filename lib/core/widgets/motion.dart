import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

bool _still(BuildContext c) => MediaQuery.maybeDisableAnimationsOf(c) ?? false;

/// Shrinks slightly under the finger and springs back, like iOS controls.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = .96});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: _down && !_still(context) ? widget.scale : 1,
          duration: Duration(milliseconds: _down ? 90 : 340),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: widget.child,
        ),
      );
}

/// Counts smoothly between values (fares, totals, seat counts).
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.value, {super.key, required this.format, this.style});
  final int value;
  final String Function(int) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value.toDouble()),
        duration: _still(context) ? Duration.zero : const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format(v.round()), style: style.tabularFigures),
      );
}

/// Full-screen "done" moment: a tick springs in, a ring expands, then it
/// closes by itself. Resolves when gone.
Future<void> showSuccess(BuildContext context, {required String title, String? message}) {
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: .35),
    transitionDuration: Duration(milliseconds: _still(context) ? 0 : 420),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: const Interval(0, .5)),
      child: ScaleTransition(
        scale: Tween(begin: .82, end: 1.0)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn)),
        child: child,
      ),
    ),
    pageBuilder: (_, _, _) => _Success(title: title, message: message),
  );
}

class _Success extends StatefulWidget {
  const _Success({required this.title, this.message});
  final String title;
  final String? message;

  @override
  State<_Success> createState() => _SuccessState();
}

class _SuccessState extends State<_Success> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
    Future<void>.delayed(const Duration(milliseconds: 1900), () {
      // Only close ourselves, never a route the user opened on top.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: context.cardColor,
            borderRadius: BorderRadius.circular(26),
            child: Container(
              width: 270,
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 92,
                    height: 92,
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, _) {
                        final ring = Curves.easeOut.transform(_c.value);
                        final tick = Curves.elasticOut
                            .transform(const Interval(.12, 1).transform(_c.value));
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 58 + 34 * ring,
                              height: 58 + 34 * ring,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: AppColors.green.withValues(alpha: (1 - ring) * .8),
                                    width: 4),
                              ),
                            ),
                            Transform.scale(
                              scale: _still(context) ? 1 : tick,
                              child: const Icon(CupertinoIcons.checkmark_circle_fill,
                                  color: AppColors.green, size: 68),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(widget.title, textAlign: TextAlign.center, style: context.text.titleLarge),
                  if (widget.message != null) ...[
                    const SizedBox(height: 6),
                    Text(widget.message!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.secondaryLabel)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

/// Horizontal padding that keeps content readable on tablets, foldables and
/// landscape phones: 16 on phones, centred at [maxWidth] beyond that.
double pagePadding(BuildContext context, {double maxWidth = 680, double min = 16}) {
  final extra = (MediaQuery.sizeOf(context).width - maxWidth) / 2;
  return extra > min ? extra : min;
}
