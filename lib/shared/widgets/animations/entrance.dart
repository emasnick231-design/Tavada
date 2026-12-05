import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';

extension EntranceAnimationX on Widget {
  /// Fade + slide-up entrance. Pass the item [index] inside lists for a
  /// pleasant stagger (capped so long lists don't wait forever).
  ///
  /// ```dart
  /// itemBuilder: (_, i) => RestaurantCard(...).entrance(index: i)
  /// ```
  ///
  /// Plays once, when the content first appears: items re-created while
  /// the user scrolls (lazy lists, rails) or rebuilt by state changes show
  /// up instantly, and nothing moves when the OS asks to reduce motion.
  Widget entrance({
    int index = 0,
    Duration delay = Duration.zero,
    double offsetY = 0.08,
    Duration duration = AppDurations.entrance,
  }) => Entrance(
    delay: delay + AppDurations.stagger * index.clamp(0, 8),
    effects: [
      FadeEffect(duration: duration, curve: AppCurves.standard),
      SlideEffect(
        begin: Offset(0, offsetY),
        end: Offset.zero,
        duration: duration,
        curve: AppCurves.emphasized,
      ),
    ],
    child: this,
  );

  /// Horizontal variant for rails (cards slide in from the right).
  Widget entranceX({int index = 0, double offsetX = 0.12}) => Entrance(
    delay: AppDurations.stagger * index.clamp(0, 6),
    effects: [
      const FadeEffect(
        duration: AppDurations.entrance,
        curve: AppCurves.standard,
      ),
      SlideEffect(
        begin: Offset(offsetX, 0),
        end: Offset.zero,
        duration: AppDurations.entrance,
        curve: AppCurves.emphasized,
      ),
    ],
    child: this,
  );

  /// Springy pop-in (badges, success icons).
  Widget popIn({Duration delay = Duration.zero}) => Entrance(
    delay: delay,
    effects: const [
      FadeEffect(duration: AppDurations.fast),
      ScaleEffect(
        begin: Offset(0.6, 0.6),
        end: Offset(1, 1),
        duration: AppDurations.slow,
        curve: AppCurves.spring,
      ),
    ],
    child: this,
  );
}

/// Runs [effects] once when it is first mounted — unless motion is reduced
/// or it is being built because the user scrolled to it.
///
/// The decision is taken once per element, so later rebuilds never restart
/// or cancel the animation.
class Entrance extends StatefulWidget {
  const Entrance({
    required this.effects,
    required this.child,
    super.key,
    this.delay = Duration.zero,
  });

  final List<Effect<dynamic>> effects;
  final Duration delay;
  final Widget child;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> {
  bool? _animate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate ??=
        !MediaQuery.disableAnimationsOf(context) && !_scrolledAway(context);
  }

  /// Whether any enclosing scrollable has moved away from its start: the
  /// widget is then appearing because of a scroll, not a new screen/data.
  static bool _scrolledAway(BuildContext context) {
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      final position = scrollable.position;
      if (position.hasPixels) {
        final start = position.hasContentDimensions
            ? position.minScrollExtent
            : 0.0;
        if (position.pixels > start + 1) return true;
      }
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (!(_animate ?? false)) return widget.child;
    return Animate(
      delay: widget.delay,
      effects: widget.effects,
      child: widget.child,
    );
  }
}
