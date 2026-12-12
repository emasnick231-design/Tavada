import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/features/catalog/domain/entities/discovery.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

/// Category as a little 3D sticker ("Breakfast"): the illustration floats
/// above a glossy disc tinted to match it, bobbing gently over its own soft
/// shadow. Pressing tilts it towards the finger with a glint; letting go
/// makes it hop. [selected] lifts it higher with a brand-orange glow.
class CategoryItem extends StatefulWidget {
  const CategoryItem({
    required this.category,
    super.key,
    this.onTap,
    this.selected = false,
    this.size = 42,
    this.width = 84,
  });

  final Category category;
  final VoidCallback? onTap;
  final bool selected;

  /// Illustration size; the disc and float room are derived from it.
  final double size;
  final double width;

  /// Height of the artwork (disc + float room) above the label.
  static double artHeight([double size = 42]) => size + 22;

  static Widget placeholder() => const CategoryItem(
    category: Category(id: 'placeholder', name: 'Category', imageUrl: ''),
  );

  /// Soft tint per category, picked from each illustration's main colour.
  static Color tintFor(String id) => switch (id) {
    'breakfast' => const Color(0xFFFFD66B),
    'brunch' => const Color(0xFFFFB38A),
    'lunch' => const Color(0xFF9BDB8E),
    'dinner' => const Color(0xFF86B8FF),
    'snacks' => const Color(0xFFC6A2FF),
    'drinks' => const Color(0xFF72D8E8),
    'rice_grains' => const Color(0xFFFFB066),
    'seafood' => const Color(0xFFFF9A8F),
    'soup_stews' => const Color(0xFFFFC870),
    'pastries' => const Color(0xFFFFA6CB),
    'vegetarian' => const Color(0xFFB2E276),
    'grilled_bbq' => const Color(0xFFFF8A66),
    _ => AppColors.primary300,
  };

  @override
  State<CategoryItem> createState() => _CategoryItemState();
}

class _CategoryItemState extends State<CategoryItem>
    with TickerProviderStateMixin {
  /// Idle bob, each category on its own rhythm so the row feels alive.
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 2600 + _seed % 5 * 220),
  );

  /// 0 → 1 while the finger is down (tilt + glint + press-in).
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    reverseDuration: const Duration(milliseconds: 420),
  );

  /// One-shot hop after a tap.
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  /// Lift when selected.
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration: AppDurations.normal,
    value: widget.selected ? 1 : 0,
  );

  /// Where the finger is, -1…1 on both axes (tilt direction).
  Offset _tilt = Offset.zero;
  bool _reduceMotion = false;

  int get _seed => widget.category.id.hashCode.abs();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _float.stop();
    } else if (!_float.isAnimating) {
      _float.value = (_seed % 100) / 100;
      unawaited(_float.repeat());
    }
  }

  @override
  void didUpdateWidget(CategoryItem old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      unawaited(widget.selected ? _lift.forward() : _lift.reverse());
    }
  }

  @override
  void dispose() {
    _float.dispose();
    _press.dispose();
    _hop.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e, Size size) {
    if (widget.onTap == null) return;
    final p = e.localPosition;
    setState(() {
      _tilt = Offset(
        ((p.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
        ((p.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
      );
    });
    if (!_reduceMotion) unawaited(_press.forward());
  }

  void _up() {
    if (!_reduceMotion) unawaited(_press.reverse());
  }

  void _tap() {
    Haptics.selection();
    if (!_reduceMotion) unawaited(_hop.forward(from: 0));
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    // Inside a loading skeleton: our own shimmering spheres instead of the
    // generic grey bones, then a soft cross-fade to the real thing.
    final loading = Skeletonizer.maybeOf(context)?.enabled ?? false;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: loading
          ? Skeleton.keep(
              key: const ValueKey('loading'),
              child: _LoadingTile(
                index: int.tryParse(widget.category.id) ?? _seed % 6,
                width: widget.width,
                size: widget.size,
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('ready'),
              child: _ready(context),
            ),
    );
  }

  Widget _ready(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final tint = CategoryItem.tintFor(widget.category.id);
    final disc = widget.size + 12;
    final artHeight = CategoryItem.artHeight(widget.size);

    return Semantics(
      button: widget.onTap != null,
      selected: widget.selected,
      label: widget.category.name,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (e) => _down(e, Size(widget.width, artHeight)),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap == null ? null : _tap,
          dragStartBehavior: DragStartBehavior.down,
          child: SizedBox(
            width: widget.width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  child: SizedBox(
                    width: widget.width,
                    height: artHeight,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _float,
                        _press,
                        _hop,
                        _lift,
                      ]),
                      builder: (context, _) => _art(
                        tint: tint,
                        disc: disc,
                        dark: dark,
                        brand: colors.brand,
                      ),
                    ),
                  ),
                ),
                AnimatedDefaultTextStyle(
                  duration: AppDurations.normal,
                  style: AppTypography.bodySmall.copyWith(
                    color: widget.selected
                        ? colors.textBrand
                        : colors.textPrimary,
                    fontWeight: widget.selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                  child: Text(
                    widget.category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _art({
    required Color tint,
    required double disc,
    required bool dark,
    required Color brand,
  }) {
    final press = Curves.easeOut.transform(_press.value);
    final lift = Curves.easeOutBack.transform(_lift.value);
    final wave = math.sin(_float.value * 2 * math.pi);
    final sway = math.sin(_float.value * 2 * math.pi + 1.3);

    // Hop: up and back down, squashing on take-off and landing.
    final h = _hop.value;
    final hopY = -math.sin(h * math.pi) * 12 * (1 - h * 0.2);
    final squash = h == 0 ? 0.0 : math.sin(h * 2 * math.pi) * 0.10;

    // Height of the illustration above the disc: idle bob + lift + hop.
    final rise = (wave + 1) / 2 * 3.5 + lift * 5 - press * 3;
    final iconY = -rise + hopY;
    final iconScale = 1 + lift * 0.06 - press * 0.05;

    // Shadow under the illustration: smaller and fainter the higher it is.
    final height = rise - hopY; // 0 … ~20
    final shadowScale = (1 - height / 26).clamp(0.45, 1.0);

    final tilt = Matrix4.identity()
      ..setEntry(3, 2, 0.0022)
      ..rotateX(-_tilt.dy * 0.45 * press)
      ..rotateY(_tilt.dx * 0.45 * press);

    final discColors = dark
        ? [
            Color.lerp(tint, AppColors.white, 0.10)!,
            Color.lerp(tint, AppColors.black, 0.25)!,
            Color.lerp(tint, AppColors.black, 0.55)!,
          ]
        : [
            Color.lerp(tint, AppColors.white, 0.78)!,
            Color.lerp(tint, AppColors.white, 0.38)!,
            tint,
          ];
    final glow = widget.selected ? brand : tint;

    return Transform(
      alignment: Alignment.center,
      transform: tilt,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          // Glossy disc: lit from the top left, tinted rim, coloured glow.
          Positioned(
            bottom: 2,
            child: Transform.scale(
              scale: 1 - press * 0.04 + lift * 0.04,
              child: Container(
                width: disc,
                height: disc,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.45),
                    radius: 0.95,
                    colors: discColors,
                    stops: const [0, 0.55, 1],
                  ),
                  border: Border.all(
                    color: widget.selected
                        ? brand.withValues(alpha: 0.9)
                        : AppColors.white.withValues(alpha: dark ? 0.10 : 0.7),
                    width: widget.selected ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color.lerp(glow, AppColors.black, 0.35)!
                          .withValues(
                            alpha: (dark ? 0.45 : 0.28) + lift * 0.18,
                          ),
                      blurRadius: 14 + lift * 6,
                      spreadRadius: -5,
                      offset: Offset(0, 7 - press * 3),
                    ),
                  ],
                ),
                child: CustomPaint(
                  painter: _GlossPainter(
                    glint: press,
                    tilt: _tilt,
                    dark: dark,
                  ),
                ),
              ),
            ),
          ),
          // Contact shadow on the disc, under the floating illustration.
          Positioned(
            bottom: 8,
            child: Transform.scale(
              scale: shadowScale,
              child: Container(
                width: widget.size * 0.66,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(
                    Radius.elliptical(40, 7),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.black.withValues(
                        alpha: (dark ? 0.40 : 0.16) * shadowScale,
                      ),
                      blurRadius: 5,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The illustration itself.
          Positioned(
            bottom: 10,
            child: Transform.translate(
              offset: Offset(0, iconY),
              child: Transform.rotate(
                angle: sway * 0.045 + _tilt.dx * press * 0.08,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(
                    iconScale * (1 + squash),
                    iconScale * (1 - squash),
                    1,
                  ),
                  child: _PopInImage(
                    source: widget.category.imageUrl,
                    size: widget.size,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Specular highlight on the disc plus a glint that sweeps across while
/// pressed (towards the finger).
class _GlossPainter extends CustomPainter {
  _GlossPainter({required this.glint, required this.tilt, required this.dark});

  final double glint;
  final Offset tilt;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    canvas
      ..save()
      ..clipPath(Path()..addOval(Offset.zero & size));

    // Soft top-left highlight (the "light source").
    final highlight = Rect.fromCenter(
      center: center + Offset(-r * 0.30, -r * 0.46),
      width: r * 1.15,
      height: r * 0.62,
    );
    canvas.drawOval(
      highlight,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.white.withValues(alpha: dark ? 0.22 : 0.75),
            AppColors.white.withValues(alpha: 0),
          ],
        ).createShader(highlight),
    );

    // Glint band that slides across while pressed.
    if (glint > 0) {
      final x = (tilt.dx * 0.5 + (glint - 0.5)) * size.width;
      final band = Rect.fromLTWH(x - r * 0.4, 0, r * 0.8, size.height);
      canvas
        ..translate(center.dx, center.dy)
        ..rotate(-0.5)
        ..translate(-center.dx, -center.dy)
        ..drawRect(
          band,
          Paint()
            ..shader = LinearGradient(
              colors: [
                AppColors.white.withValues(alpha: 0),
                AppColors.white.withValues(alpha: 0.45 * glint),
                AppColors.white.withValues(alpha: 0),
              ],
            ).createShader(band),
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlossPainter old) =>
      old.glint != glint || old.tilt != tilt || old.dark != dark;
}

/// The illustration, popping in with a little spring once decoded instead
/// of fading out of a grey box (the sphere already holds its place).
class _PopInImage extends StatelessWidget {
  const _PopInImage({required this.source, required this.size});

  final String source;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!source.startsWith('assets/')) {
      return AppImage(source, width: size, height: size, fit: BoxFit.contain);
    }
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: Image(
        image: ResizeImage(
          AssetImage(source),
          width: (size * dpr).round(),
        ),
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || reduceMotion) return child;
          if (frame == null) return const SizedBox.shrink();
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 460),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 6 * (1 - t)),
                child: Transform.scale(scale: 0.55 + 0.45 * t, child: child),
              ),
            ),
            child: child,
          );
        },
      ),
    );
  }
}

/// Loading look: soft spheres the same size as the real ones with a light
/// wave travelling along the row, and a rounded bar for the name.
class _LoadingTile extends StatefulWidget {
  const _LoadingTile({
    required this.index,
    required this.width,
    required this.size,
  });

  final int index;
  final double width;
  final double size;

  @override
  State<_LoadingTile> createState() => _LoadingTileState();
}

class _LoadingTileState extends State<_LoadingTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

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
    final disc = widget.size + 12;
    final textHeight = MediaQuery.textScalerOf(context).scale(18);
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: CategoryItem.artHeight(widget.size),
              child: AnimatedBuilder(
                animation: _wave,
                builder: (context, _) {
                  // Each tile is a step behind the previous one: a wave.
                  final phase = (_wave.value - widget.index * 0.12) % 1.0;
                  final pulse = math.sin(phase * math.pi); // 0 → 1 → 0
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Transform.translate(
                        offset: Offset(0, -3 * pulse),
                        child: Transform.scale(
                          scale: 0.95 + 0.05 * pulse,
                          child: _ShimmerSphere(
                            size: disc,
                            base: colors.skeletonBase,
                            highlight: colors.skeletonHighlight,
                            sweep: phase,
                            pulse: pulse,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              height: textHeight,
              child: Center(
                child: AnimatedBuilder(
                  animation: _wave,
                  builder: (context, _) {
                    final phase = (_wave.value - widget.index * 0.12) % 1.0;
                    final pulse = math.sin(phase * math.pi);
                    return Container(
                      width: widget.width * 0.56,
                      height: 9,
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          colors.skeletonBase,
                          colors.skeletonHighlight,
                          pulse,
                        ),
                        borderRadius: AppRadii.pillAll,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A soft, slightly glossy placeholder sphere with a highlight sweeping
/// across it.
class _ShimmerSphere extends StatelessWidget {
  const _ShimmerSphere({
    required this.size,
    required this.base,
    required this.highlight,
    required this.sweep,
    required this.pulse,
  });

  final double size;
  final Color base;
  final Color highlight;
  final double sweep;
  final double pulse;

  @override
  Widget build(BuildContext context) {
    final x = -1.6 + sweep * 3.2; // sweeps from left to right
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 0.95,
          colors: [Color.lerp(base, highlight, 0.6 + 0.4 * pulse)!, base],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05 + 0.04 * pulse),
            blurRadius: 10,
            spreadRadius: -4,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment(x - 0.6, -0.4),
          end: Alignment(x + 0.6, 0.4),
          colors: [
            highlight.withValues(alpha: 0),
            highlight.withValues(alpha: 0.9),
            highlight.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}
