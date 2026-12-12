import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/shared/widgets/media/app_image.dart';

/// A photo presented as a little 3D card: it floats over a soft, layered
/// shadow, catches the light along a fine glass rim and sheen, and, inside
/// a scroll view, drifts within its frame as you scroll (parallax), as if
/// the frame were a window onto the food.
///
/// It fills its parent, so give it a sized slot (e.g. `Positioned.fill`).
/// The loading shimmer of [AppImage] shows through, shadow and all, inside an
/// `AppSkeleton`. Parallax is off when the system asks for reduced motion.
class DepthImage extends StatelessWidget {
  const DepthImage(
    this.source, {
    required this.borderRadius,
    super.key,
    this.heroTag,
    this.parallax = 0.14,
    this.lift = 1,
  });

  final String source;
  final BorderRadius borderRadius;
  final Object? heroTag;

  /// How much larger than its frame the photo is along the scroll axis: the
  /// distance it travels as the card crosses the screen. 0 turns it off.
  final double parallax;

  /// Scales the shadow: 1 for big cards, less for small ones.
  final double lift;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final ink = dark ? Colors.black : const Color(0xFF101828);
    final scrollable = Scrollable.maybeOf(context);
    final still = MediaQuery.disableAnimationsOf(context);

    Widget photo = LayoutBuilder(
      builder: (frameContext, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        if (scrollable == null ||
            still ||
            parallax == 0 ||
            !width.isFinite ||
            !height.isFinite) {
          return AppImage(source, width: width, height: height);
        }
        final horizontal =
            axisDirectionToAxis(scrollable.axisDirection) == Axis.horizontal;
        return Flow(
          delegate: _ParallaxDelegate(
            scrollable: scrollable,
            frame: frameContext,
            horizontal: horizontal,
            extra: parallax,
          ),
          children: [
            AppImage(
              source,
              width: horizontal ? width * (1 + parallax) : width,
              height: horizontal ? height : height * (1 + parallax),
            ),
          ],
        );
      },
    );

    photo = ClipRRect(borderRadius: borderRadius, child: photo);
    if (heroTag != null) {
      photo = Hero(tag: heroTag!, transitionOnUserGestures: true, child: photo);
    }

    return Skeleton.keep(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            // Key light from above: a soft pool under the card…
            BoxShadow(
              color: ink.withValues(alpha: (dark ? 0.55 : 0.13) * lift),
              offset: Offset(0, 12 * lift),
              blurRadius: 24 * lift,
              spreadRadius: -10 * lift,
            ),
            // …and a tight contact shadow where it meets the page.
            BoxShadow(
              color: ink.withValues(alpha: (dark ? 0.35 : 0.06) * lift),
              offset: const Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: DecoratedBox(
          // Glass: a hairline rim that is brightest on top where the light
          // hits, and a faint sheen across the upper corner.
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: Colors.white.withValues(alpha: dark ? 0.08 : 0.16),
              width: 0.8,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: const Alignment(0.2, 0.1),
              colors: [
                Colors.white.withValues(alpha: dark ? 0.07 : 0.12),
                Colors.white.withValues(alpha: 0),
              ],
            ),
          ),
          child: photo,
        ),
      ),
    );
  }
}

/// Slides the oversized photo against the scroll: at the leading edge of the
/// viewport it shows the photo's start, at the trailing edge its end.
class _ParallaxDelegate extends FlowDelegate {
  _ParallaxDelegate({
    required this.scrollable,
    required this.frame,
    required this.horizontal,
    required this.extra,
  }) : super(repaint: scrollable.position);

  final ScrollableState scrollable;
  final BuildContext frame;
  final bool horizontal;
  final double extra;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      horizontal
      ? BoxConstraints.tightFor(
          width: constraints.maxWidth * (1 + extra),
          height: constraints.maxHeight,
        )
      : BoxConstraints.tightFor(
          width: constraints.maxWidth,
          height: constraints.maxHeight * (1 + extra),
        );

  @override
  void paintChildren(FlowPaintingContext context) {
    var t = 0.5;
    final viewport = scrollable.context.findRenderObject();
    final box = frame.findRenderObject();
    if (viewport is RenderBox &&
        box is RenderBox &&
        viewport.hasSize &&
        box.hasSize &&
        box.attached) {
      final centre = box.localToGlobal(
        box.size.center(Offset.zero),
        ancestor: viewport,
      );
      t = horizontal
          ? centre.dx / viewport.size.width
          : centre.dy / viewport.size.height;
      t = t.clamp(0.0, 1.0);
    }
    final size = context.size;
    context.paintChild(
      0,
      transform: Matrix4.translationValues(
        horizontal ? -size.width * extra * t : 0,
        horizontal ? 0 : -size.height * extra * t,
        0,
      ),
    );
  }

  @override
  bool shouldRepaint(_ParallaxDelegate old) =>
      old.scrollable != scrollable ||
      old.frame != frame ||
      old.horizontal != horizontal ||
      old.extra != extra;
}
