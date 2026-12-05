import 'package:flutter/animation.dart';

/// Motion tokens: durations and curves used across transitions and
/// micro-interactions. Keep motion consistent by never hard-coding these.
///
/// The feel we aim for is "Instagram fast": screens settle in ~300 ms on
/// decelerating curves, content follows with short, subtle staggers and
/// taps answer immediately with a springy scale.
abstract final class AppDurations {
  static const instant = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 420);
  static const slower = Duration(milliseconds: 650);

  /// Push / pop of full screens.
  static const page = Duration(milliseconds: 320);
  static const pageReverse = Duration(milliseconds: 280);

  /// Slide-up screens and bottom sheets.
  static const modal = Duration(milliseconds: 380);
  static const modalReverse = Duration(milliseconds: 260);

  /// Content entrance (fade + slide-up of list items and sections).
  static const entrance = Duration(milliseconds: 320);

  /// Delay between items of a staggered list entrance.
  static const stagger = Duration(milliseconds: 40);

  /// Minimum time a skeleton stays on screen to avoid flicker.
  static const minSkeleton = Duration(milliseconds: 350);
}

abstract final class AppCurves {
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Cubic(0.2, 0, 0, 1);
  static const Curve decelerate = Cubic(0.05, 0.7, 0.1, 1);
  static const Curve accelerate = Cubic(0.3, 0, 0.8, 0.15);
  static const Curve spring = Curves.easeOutBack;
  static const Curve bounce = Curves.elasticOut;

  /// Page push: quick start, long soft landing (iOS / Instagram feel).
  static const Curve page = Cubic(0.2, 0.9, 0.1, 1);

  /// Sheets and slide-up screens: critically damped "spring" without an
  /// overshoot (an overshoot would open a gap under the sheet).
  static const Curve sheet = Cubic(0.32, 0.72, 0, 1);

  /// Small, lively overshoot for icon bounces and badge bumps.
  static const Curve pop = Cubic(0.34, 1.56, 0.64, 1);
}
