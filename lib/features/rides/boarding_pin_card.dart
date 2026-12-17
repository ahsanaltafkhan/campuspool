import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/liquid_glass.dart';

/// Rider's boarding PIN on a Liquid Glass card. Tabular figures, large
/// digits, hidden until tapped (so it isn't shoulder-surfed at the gate).
class BoardingPinCard extends StatefulWidget {
  const BoardingPinCard({super.key, required this.pin, this.plate});
  final String? pin;
  final String? plate;

  @override
  State<BoardingPinCard> createState() => _BoardingPinCardState();
}

class _BoardingPinCardState extends State<BoardingPinCard> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final pin = widget.pin;
    return LiquidGlass(
      tint: AppColors.blue.withValues(alpha: context.isDark ? 0.22 : 0.12),
      padding: const EdgeInsets.all(18),
      onTap: pin == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              setState(() => _revealed = !_revealed);
            },
      semanticLabel: pin == null
          ? 'Boarding PIN loading'
          : (_revealed ? 'Boarding PIN ${pin.split('').join(' ')}' : 'Tap to reveal boarding PIN'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 18, color: AppColors.blue),
              const SizedBox(width: 6),
              const Text('Boarding PIN', style: TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(_revealed ? 'Tap to hide' : 'Tap to reveal',
                  style: TextStyle(color: context.secondaryLabel, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < 4; i++)
                AnimatedSwitcher(
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: Text(
                    pin == null ? '–' : (_revealed ? pin[i] : '•'),
                    key: ValueKey('$_revealed$i'),
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Show this to your driver when you board${widget.plate == null ? '' : ' (plate ${widget.plate})'}. '
            'Never share it before you are in the right car.',
            style: TextStyle(color: context.secondaryLabel, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
