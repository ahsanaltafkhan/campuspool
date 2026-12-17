import 'package:flutter/widgets.dart';

/// Spring presets tuned to feel like UIKit's default springs.
class Springs {
  const Springs._();

  /// Snappy, slightly under-damped — sheets and cards.
  static final snappy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: 0.82,
  );

  /// Bouncy — PIN keys and confirmation pops.
  static final bouncy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 600,
    ratio: 0.55,
  );

  /// Critically damped — used when reduce-motion is on (no overshoot).
  static final calm = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 300,
    ratio: 1.0,
  );

  static SpringDescription of(BuildContext context, SpringDescription s) =>
      reduceMotion(context) ? calm : s;

  /// Honour the OS "remove animations" setting.
  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Projects where a fling with [velocity] (px/s) would come to rest, the
  /// same idea as UIScrollView deceleration. Used to pick snap targets.
  static double project(double position, double velocity,
      {double decelerationRate = 0.99}) {
    return position + (velocity / 1000.0) * decelerationRate / (1 - decelerationRate);
  }
}
