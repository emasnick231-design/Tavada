import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:tavada_eats/core/l10n/gen/app_localizations.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/media/brand_mark.dart';

/// Page-level loader: a pocket-sized, looping version of the splash.
///
/// The brand mark flips in 3D and hops, sizzle rings ripple out as it
/// lands, little dishes circle it on a tilted orbit (passing behind and in
/// front of it) and warm sparks rise off the pan. On first show the dishes
/// burst out from behind the mark, just like on launch.
///
/// Every motion repeats on a whole number of cycles, so the loop has no
/// seam. With "reduce motion" on, nothing flips or travels: the mark only
/// breathes with the dishes resting around it.
class SizzleLoader extends StatefulWidget {
  const SizzleLoader({super.key, this.semanticLabel});

  /// Screen-reader label; defaults to the localized "Loading".
  final String? semanticLabel;

  /// One full loop: an orbit of the dishes and one flip of the mark.
  static const Duration period = Duration(milliseconds: 2800);

  /// Fixed box the loader occupies, so it never shifts layout.
  static const Size extent = Size(200, 150);

  @override
  State<SizzleLoader> createState() => _SizzleLoaderState();
}

class _SizzleLoaderState extends State<SizzleLoader>
    with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: SizzleLoader.period,
  );
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;
  bool _reduced = false;

  static final List<ImageProvider> _dishes = [
    for (final dish in [
      Assets.images.dishes.chefLolaJollof,
      Assets.images.dishes.beefSuya,
      Assets.images.dishes.chapman,
      Assets.images.dishes.efoRiro,
    ])
      // Drawn at most ~30pt wide.
      ResizeImage(dish.provider(), width: 120),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_started) return;
    _started = true;
    for (final image in _dishes) {
      unawaited(precacheImage(image, context));
    }
    unawaited(_loop.repeat());
    if (_reduced) {
      _intro.value = 1;
    } else {
      unawaited(_intro.forward());
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label =
        widget.semanticLabel ??
        Localizations.of<AppLocalizations>(
          context,
          AppLocalizations,
        )?.commonLoading ??
        'Loading';
    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.fromSize(
            size: SizzleLoader.extent,
            child: AnimatedBuilder(
              animation: Listenable.merge([_loop, _intro]),
              builder: (context, _) => _Scene(
                t: _loop.value,
                intro: _intro.value,
                reduced: _reduced,
                dishes: _dishes,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Timeline of one loop, as fractions of [SizzleLoader.period].
abstract final class _T {
  static double seg(double t, double from, double to, [Curve? curve]) {
    final v = ((t - from) / (to - from)).clamp(0.0, 1.0);
    return curve == null ? v : curve.transform(v);
  }

  /// The mark's flip (first third of the loop).
  static double flip(double t) => seg(t, 0, 0.34, Curves.easeInOutCubic);

  /// When the mark lands and the rings go out.
  static const double landing = 0.32;
}

class _Scene extends StatelessWidget {
  const _Scene({
    required this.t,
    required this.intro,
    required this.reduced,
    required this.dishes,
  });

  final double t;
  final double intro;
  final bool reduced;
  final List<ImageProvider> dishes;

  static const double _markSize = 52;
  static const double _dishSize = 30;
  static const double _orbitRx = 68;
  static const double _orbitRy = 22;

  @override
  Widget build(BuildContext context) {
    const box = SizzleLoader.extent;
    final center = Offset(box.width / 2, box.height / 2 - 4);
    final flip = reduced ? 0.0 : _T.flip(t);
    final arc = math.sin(flip * math.pi); // 0 → 1 → 0 over the flip
    final breathe = reduced ? (1 - math.cos(t * math.pi * 2)) / 2 : 0.0;
    final markIn = _T.seg(intro, 0, 0.55, Curves.easeOutBack);

    final placed = <({double z, Widget widget})>[];
    for (var i = 0; i < dishes.length; i++) {
      // Each dish bursts out from behind the mark, one after another.
      final out = _T.seg(
        intro,
        0.1 + i * 0.1,
        0.6 + i * 0.1,
        Curves.easeOutBack,
      );
      if (out <= 0) continue;
      final spin = reduced ? 0.0 : t * math.pi * 2;
      final angle = spin + i * (2 * math.pi / dishes.length) + math.pi / 4;
      final depth = math.sin(angle); // -1 far … 1 near
      final x = center.dx + math.cos(angle) * _orbitRx * out;
      final y = center.dy + depth * _orbitRy * out + 2;
      final d = _dishSize * (0.68 + 0.32 * (depth + 1) / 2) * out;
      placed.add((
        z: depth,
        widget: Positioned(
          key: ValueKey<int>(i),
          left: x - d / 2,
          top: y - d / 2,
          width: d,
          height: d,
          child: Opacity(
            opacity: out.clamp(0.0, 1.0),
            child: _Dish(image: dishes[i], dim: (1 - depth) / 2 * 0.3),
          ),
        ),
      ));
    }
    placed.sort((a, b) => a.z.compareTo(b.z));

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          key: const ValueKey('backdrop'),
          child: CustomPaint(
            painter: _SizzlePainter(
              t: t,
              intro: intro,
              reduced: reduced,
              center: center,
              ringFrom: _markSize * 0.62,
            ),
          ),
        ),
        for (final d in placed)
          if (d.z < 0) d.widget,
        Positioned(
          key: const ValueKey('mark'),
          left: center.dx - _markSize / 2,
          top: center.dy - _markSize / 2,
          width: _markSize,
          height: _markSize,
          child: Transform.translate(
            // A little hop while it flips.
            offset: Offset(0, -7 * arc),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0016)
                ..rotateY(flip * 2 * math.pi)
                ..rotateX(arc * 0.25),
              child: Transform.scale(
                scale: markIn * (1 + 0.08 * arc + 0.04 * breathe),
                child: BrandMark(size: _markSize, shadow: 0.75 - 0.35 * arc),
              ),
            ),
          ),
        ),
        for (final d in placed)
          if (d.z >= 0) d.widget,
      ],
    );
  }
}

/// A tiny round dish photo with a white rim; [dim] shades the ones at the
/// back of the orbit.
class _Dish extends StatelessWidget {
  const _Dish({required this.image, required this.dim});

  final ImageProvider image;
  final double dim;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary100,
        border: Border.all(color: AppColors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary950.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: image,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
                opacity: sync || frame != null ? 1 : 0,
                duration: AppDurations.fast,
                child: child,
              ),
            ),
            ColoredBox(color: AppColors.primary950.withValues(alpha: dim)),
          ],
        ),
      ),
    );
  }
}

typedef _Spark = ({
  double x,
  double start,
  double size,
  double sway,
  int wobble,
  bool gold,
});

/// Warm glow behind the mark, sizzle rings when it lands and sparks
/// rising off the pan.
class _SizzlePainter extends CustomPainter {
  _SizzlePainter({
    required this.t,
    required this.intro,
    required this.reduced,
    required this.center,
    required this.ringFrom,
  });

  final double t;
  final double intro;
  final bool reduced;
  final Offset center;
  final double ringFrom;

  static final List<_Spark> _sparks = List.generate(10, (i) {
    final r = math.Random(i * 7919 + 31);
    return (
      x: r.nextDouble() * 2 - 1,
      start: r.nextDouble(),
      size: 1.1 + r.nextDouble() * 1.6,
      sway: r.nextDouble() * math.pi * 2,
      wobble: 1 + r.nextInt(2),
      gold: r.nextBool(),
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final appear = _T.seg(intro, 0.2, 0.8);
    if (appear <= 0) return;

    // Rings: two ripples out of the mark as it lands.
    final rings = <double>[
      for (var i = 0; i < 2; i++)
        reduced
            ? 0
            : _T.seg(t, _T.landing + i * 0.13, _T.landing + i * 0.13 + 0.5),
    ];

    // Glow swells a touch with each landing.
    final pulse = reduced
        ? (1 - math.cos(t * math.pi * 2)) / 2
        : math.sin(rings[0] * math.pi);
    canvas.drawCircle(
      center,
      ringFrom * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.primary400.withValues(
              alpha: (0.14 + 0.08 * pulse) * appear,
            ),
            AppColors.primary400.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: ringFrom * 2.4)),
    );

    for (final p in rings) {
      if (p <= 0 || p >= 1) continue;
      final eased = Curves.easeOutCubic.transform(p);
      canvas.drawCircle(
        center,
        ringFrom + eased * 46,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * (1 - eased) + 0.5
          ..color = AppColors.primary400.withValues(
            alpha: 0.5 * (1 - eased) * appear,
          ),
      );
    }

    if (reduced) return;
    final paint = Paint();
    for (final s in _sparks) {
      // One full rise per loop keeps the sparks seamless.
      final rise = (s.start + t) % 1.0;
      final life = math.sin(rise * math.pi);
      final dx = math.sin(s.sway + t * math.pi * 2 * s.wobble) * 5;
      final pos = Offset(
        center.dx + s.x * 44 + dx,
        center.dy + 8 - rise * 74,
      );
      paint
        ..color = (s.gold ? AppColors.gold400 : AppColors.primary400)
            .withValues(alpha: 0.6 * life * appear)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.size * 0.6);
      canvas.drawCircle(pos, s.size * (0.6 + 0.4 * life), paint);
    }
  }

  @override
  bool shouldRepaint(_SizzlePainter old) =>
      old.t != t ||
      old.intro != intro ||
      old.reduced != reduced ||
      old.center != center ||
      old.ringFrom != ringFrom;
}
