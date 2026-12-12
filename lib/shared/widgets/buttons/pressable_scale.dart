import 'package:flutter/widgets.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';
import 'package:tavada_eats/core/utils/haptics.dart';

/// Wraps any widget with a springy "press" scale + optional haptic tick.
/// The default tap affordance for cards, tiles and custom buttons.
///
/// Give [tilt] (radians, ~0.08–0.16) for cards: the press also leans the card
/// in 3D towards the finger, like pushing on a real card, and springs back on
/// release. Off when the system asks for reduced motion.
class PressableScale extends StatefulWidget {
  const PressableScale({
    required this.child,
    super.key,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.haptic = true,
    this.enabled = true,
    this.behavior = HitTestBehavior.opaque,
    this.semanticLabel,
    this.tilt = 0,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  final bool enabled;
  final HitTestBehavior behavior;
  final String? semanticLabel;

  /// Largest 3D lean on press, in radians; 0 turns it off.
  final double tilt;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  /// Where the finger went down, from -1 (left/top) to 1 (right/bottom).
  Offset _touch = Offset.zero;

  void _down(TapDownDetails details) {
    final box = context.findRenderObject();
    if (widget.tilt > 0 && box is RenderBox && box.hasSize) {
      final size = box.size;
      _touch = Offset(
        (details.localPosition.dx / size.width * 2 - 1).clamp(-1, 1),
        (details.localPosition.dy / size.height * 2 - 1).clamp(-1, 1),
      );
    }
    _setPressed(true);
  }

  bool get _interactive =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _setPressed(bool value) {
    if (_pressed == value || !_interactive) return;
    setState(() => _pressed = value);
  }

  Widget _tilted(Widget child) {
    if (widget.tilt == 0 || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final lean = _pressed && _interactive ? _touch : Offset.zero;
    return TweenAnimationBuilder<Offset>(
      tween: Tween(end: lean),
      duration: _pressed ? AppDurations.fast : AppDurations.slower,
      curve: _pressed ? Curves.easeOutCubic : AppCurves.spring,
      builder: (context, t, child) => Transform(
        alignment: Alignment.center,
        // The pressed side sinks away from the viewer.
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateX(t.dy * widget.tilt)
          ..rotateY(-t.dx * widget.tilt),
        child: child,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: _interactive,
      label: widget.semanticLabel,
      enabled: widget.enabled,
      child: GestureDetector(
        behavior: widget.behavior,
        onTapDown: _down,
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: _interactive && widget.onTap != null
            ? () {
                if (widget.haptic) Haptics.selection();
                widget.onTap!();
              }
            : null,
        onLongPress: _interactive ? widget.onLongPress : null,
        child: AnimatedScale(
          scale: _pressed ? widget.scale : 1,
          duration: _pressed ? AppDurations.instant : AppDurations.normal,
          curve: _pressed ? Curves.easeOut : AppCurves.spring,
          child: _tilted(widget.child),
        ),
      ),
    );
  }
}
