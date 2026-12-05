import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Chat typing indicator: three soft, pearly dots rolling in a wave.
///
/// For loading states use `AppLoader` (the 3D bubble loader) instead — this
/// widget is intentionally quieter so it reads as "someone is typing".
class BouncingDots extends StatefulWidget {
  const BouncingDots({
    required this.color,
    super.key,
    this.dotSize = 7,
    this.spacing = 5,
    this.semanticLabel,
  });

  final Color color;
  final double dotSize;
  final double spacing;
  final String? semanticLabel;

  @override
  State<BouncingDots> createState() => _BouncingDotsState();
}

class _BouncingDotsState extends State<BouncingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final size = widget.dotSize;
    final lift = size * 0.55;
    final highlight = Color.lerp(widget.color, const Color(0xFFFFFFFF), 0.45)!;
    final dot = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 0.9,
          colors: [highlight, widget.color],
        ),
      ),
      child: SizedBox.square(dimension: size),
    );
    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox(
        height: size + lift,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(3, (i) {
              final t = (_controller.value - i * 0.15) % 1.0;
              // A smooth hump for the first 60 % of the cycle, then rest.
              final wave = t < 0.6
                  ? math.pow(math.sin(t / 0.6 * math.pi), 2).toDouble()
                  : 0.0;
              return Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : widget.spacing),
                child: Opacity(
                  opacity: 0.4 + 0.6 * wave,
                  child: Transform.translate(
                    offset: Offset(0, reduceMotion ? 0 : -lift * wave),
                    child: Transform.scale(
                      scale: reduceMotion ? 1 : 0.85 + 0.15 * wave,
                      child: dot,
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
