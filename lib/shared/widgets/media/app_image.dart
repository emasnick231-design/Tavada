import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/media/app_icon.dart';

/// Displays an image from a bundled asset (`assets/...`), a URL or a file
/// on the device (an absolute path).
///
/// API payloads (mock or real) carry image references as strings, so this is
/// the one widget that renders any of them. While loading it shows a soft
/// shimmer (a light wave travelling across the screen, so a row of cards
/// ripples), then the picture settles in with a fade and a gentle zoom-out.
/// An error shows a fallback icon. Pass [heroTag] to animate between screens.
class AppImage extends StatelessWidget {
  const AppImage(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.heroTag,
    this.alignment = Alignment.center,
    this.semanticLabel,
  });

  final String source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Object? heroTag;
  final Alignment alignment;
  final String? semanticLabel;

  bool get _isNetwork => source.startsWith('http');

  /// A picture saved on the device, e.g. a profile photo the user picked.
  bool get _isFile => source.startsWith('/') || source.startsWith('file://');

  ImageProvider<Object> get _provider => _isFile
      ? FileImage(File(source.replaceFirst('file://', '')))
      : AssetImage(source);

  @override
  Widget build(BuildContext context) {
    // Rounds itself too: a loading skeleton paints it without our clip.
    final placeholder = LoadingShimmer(
      width: width,
      height: height,
      borderRadius: borderRadius,
    );
    final skeleton = Skeletonizer.maybeOf(context)?.enabled ?? false;
    Widget image;
    if (source.isEmpty && skeleton) {
      // Placeholder data inside a loading skeleton: our own shimmer rather
      // than a grey bone with a gallery icon.
      image = Skeleton.keep(child: placeholder);
    } else if (source.isEmpty) {
      image = _Fallback(width: width, height: height);
    } else if (_isNetwork) {
      image = CachedNetworkImage(
        imageUrl: source,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        fadeInDuration: AppDurations.normal,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => _Fallback(width: width, height: height),
      );
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cacheWidth = width != null && width!.isFinite
          ? (width! * dpr).round()
          : null;
      image = Image(
        image: ResizeImage.resizeIfNeeded(cacheWidth, null, _provider),
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          // Passthrough keeps tight constraints (e.g. Positioned.fill), so
          // `BoxFit.cover` images still fill their slot.
          return Stack(
            fit: StackFit.passthrough,
            alignment: Alignment.center,
            children: [
              if (frame == null) placeholder else _Reveal(child: child),
            ],
          );
        },
        errorBuilder: (_, _, _) => _Fallback(width: width, height: height),
      );
    }

    if (borderRadius != null) {
      image = ClipRRect(borderRadius: borderRadius!, child: image);
    }
    if (heroTag != null) {
      image = Hero(
        tag: heroTag!,
        transitionOnUserGestures: true,
        child: image,
      );
    }
    return image;
  }
}

/// The picture arriving: fades in while settling from a slight zoom, like a
/// photo coming into focus.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 560),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.scale(scale: 1.06 - 0.06 * t, child: child),
        ),
        child: child,
      ),
    );
  }
}

/// Loading look for any picture: a soft base with a light sweep.
///
/// The sweep's timing follows the widget's position on screen, so a row or
/// grid of these ripples left to right like a wave instead of blinking in
/// unison. Static when the system asks for reduced motion.
class LoadingShimmer extends StatefulWidget {
  const LoadingShimmer({super.key, this.width, this.height, this.borderRadius});

  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  @override
  State<LoadingShimmer> createState() => _LoadingShimmerState();
}

class _LoadingShimmerState extends State<LoadingShimmer>
    with SingleTickerProviderStateMixin {
  // Same rhythm as the skeleton shimmer on text, so they move together.
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..addListener(_track);

  /// How far behind the wave this one runs, from its place on screen.
  double _lag = 0;

  /// False while the element is out of the tree (it can't be measured).
  bool _active = true;

  @override
  void deactivate() {
    _active = false;
    _wave.stop();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
    if (!MediaQuery.disableAnimationsOf(context)) unawaited(_wave.repeat());
  }

  void _track() {
    if (!_active) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final screen = MediaQuery.sizeOf(context);
    final at = box.localToGlobal(box.size.center(Offset.zero));
    _lag =
        (at.dx / math.max(screen.width, 1)) * 0.45 +
        (at.dy / math.max(screen.height, 1)) * 0.2;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      unawaited(_wave.repeat());
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Repaints every frame while loading: keep that off the card around it.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _wave,
        builder: (context, _) {
          final phase = (_wave.value - _lag) % 1.0;
          final glow = math.sin(phase * math.pi); // 0 → 1 → 0
          final x = -2.2 + phase * 4.4; // sweeps left → right
          // The base breathes a touch brighter as the light passes.
          final base = Color.lerp(
            colors.skeletonBase,
            colors.skeletonHighlight,
            0.25 * glow,
          )!;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: widget.borderRadius,
              gradient: LinearGradient(
                begin: Alignment(x - 1, -0.3),
                end: Alignment(x + 1, 0.3),
                colors: [
                  base,
                  Color.lerp(base, colors.skeletonHighlight, .9)!,
                  base,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    color: context.colors.surfaceMuted,
    alignment: Alignment.center,
    child: AppIcon(
      Assets.icons.galleryLinear,
      color: context.colors.textDisabled,
    ),
  );
}
