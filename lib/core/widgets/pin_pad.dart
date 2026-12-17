import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/springs.dart';
import '../theme/app_theme.dart';

/// Interactive 4-digit PIN entry: spring-animated digit slots, a custom
/// keypad with per-key spring "press" feedback and haptics, and a spring
/// shake for a wrong PIN.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onCompleted,
    this.length = 4,
    this.enabled = true,
  });

  /// Return `true` if the PIN was accepted; `false` triggers the shake.
  final Future<bool> Function(String pin) onCompleted;
  final int length;
  final bool enabled;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _busy = false;
  late final AnimationController _shake = AnimationController.unbounded(vsync: this);

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _press(String key) async {
    if (!widget.enabled || _busy) return;
    if (key == '<') {
      if (_pin.isEmpty) return;
      HapticFeedback.selectionClick();
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
      return;
    }
    if (_pin.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += key);
    if (_pin.length == widget.length) {
      setState(() => _busy = true);
      final ok = await widget.onCompleted(_pin);
      if (!mounted) return;
      if (ok) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.heavyImpact();
        if (!Springs.reduceMotion(context)) {
          _shake.value = 0;
          // Start with a sideways velocity; the bouncy spring oscillates
          // back to rest, giving the classic "wrong passcode" shake.
          await _shake.animateWith(SpringSimulation(
            SpringDescription.withDampingRatio(mass: 1, stiffness: 900, ratio: 0.18),
            0,
            0,
            -1800,
          ));
        }
        if (mounted) setState(() => _pin = '');
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final digitStyle = context.text.headlineMedium.tabularFigures;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) =>
              Transform.translate(offset: Offset(_shake.value / 40, 0), child: child),
          child: Semantics(
            label: 'Boarding PIN, ${_pin.length} of ${widget.length} digits entered',
            liveRegion: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.length, (i) {
                final filled = i < _pin.length;
                return _DigitSlot(
                  key: ValueKey('slot$i'),
                  filled: filled,
                  child: Text(filled ? _pin[i] : '', style: digitStyle),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _Keypad(onKey: _press, enabled: widget.enabled && !_busy),
      ],
    );
  }
}

class _DigitSlot extends StatelessWidget {
  const _DigitSlot({super.key, required this.filled, required this.child});
  final bool filled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = Springs.reduceMotion(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: filled ? 1.0 : 0.92),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 380),
      curve: reduce ? Curves.linear : Curves.elasticOut,
      builder: (context, s, c) => Transform.scale(scale: s, child: c),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(horizontal: 7),
        width: 56,
        height: 66,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.isDark ? const Color(0xFF2C2C2E) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: filled ? AppColors.blue : Colors.grey.withValues(alpha: 0.3),
            width: filled ? 2 : 1,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.enabled});
  final void Function(String) onKey;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '<'];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.6,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final k in keys)
            k.isEmpty
                ? const SizedBox.shrink()
                : _SpringKey(
                    label: k,
                    enabled: enabled,
                    onTap: () => onKey(k),
                  ),
        ],
      ),
    );
  }
}

class _SpringKey extends StatefulWidget {
  const _SpringKey({required this.label, required this.onTap, required this.enabled});
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  State<_SpringKey> createState() => _SpringKeyState();
}

class _SpringKeyState extends State<_SpringKey> with SingleTickerProviderStateMixin {
  late final AnimationController _s = AnimationController.unbounded(vsync: this, value: 1);

  void _to(double v) {
    if (Springs.reduceMotion(context)) return;
    _s.animateWith(SpringSimulation(Springs.bouncy, _s.value, v, _s.velocity));
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isBack = widget.label == '<';
    return Semantics(
      button: true,
      label: isBack ? 'Delete digit' : widget.label,
      child: GestureDetector(
        onTapDown: widget.enabled ? (_) => _to(0.86) : null,
        onTapUp: widget.enabled ? (_) => _to(1) : null,
        onTapCancel: () => _to(1),
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedBuilder(
          animation: _s,
          builder: (context, child) => Transform.scale(
            scale: math.max(0.7, _s.value),
            child: child,
          ),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isBack
                  ? Colors.transparent
                  : (context.isDark ? const Color(0xFF2C2C2E) : Colors.white),
              borderRadius: BorderRadius.circular(18),
            ),
            child: isBack
                ? const Icon(Icons.backspace_outlined)
                : Text(widget.label,
                    style: context.text.headlineSmall.tabularFigures
                        .copyWith(fontWeight: FontWeight.w500)),
          ),
        ),
      ),
    );
  }
}
