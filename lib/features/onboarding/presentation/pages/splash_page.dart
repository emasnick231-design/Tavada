import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/app/flavor/flavor_config.dart';
import 'package:tavada_eats/app/router/app_router.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/models/models.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/media/brand_mark.dart';

/// Animated launch screen. It picks up exactly where the native splash
/// leaves off (brand orange, logo mark in the centre), then:
///
/// 1. the mark flips in 3D while "sizzle" rings ripple out,
/// 2. dishes burst from behind it onto a tilted 3D orbit, embers rise,
/// 3. the wordmark drops in letter by letter, then the tagline,
/// 4. the dishes are pulled back in and we zoom *through* the white plate
///    of the mark into the app (which starts on white).
///
/// With reduced motion it is a short, calm fade instead.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  /// Whole sequence, including the zoom-through exit.
  static const duration = Duration(milliseconds: 2700);

  /// Calm version used when the system asks for reduced motion.
  static const reducedDuration = Duration(milliseconds: 1300);

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SplashPage.duration,
  );

  bool _started = false;
  bool _reduced = false;
  bool _buzzed = false;

  static final List<AssetGenImage> _dishes = [
    Assets.images.dishes.chefLolaJollof,
    Assets.images.dishes.beefSuya,
    Assets.images.dishes.efoRiro,
    Assets.images.dishes.fishPepperSoup,
    Assets.images.dishes.gizdodo,
    Assets.images.dishes.chapman,
  ];

  /// Dish photos are decoded small: they are drawn at most ~70pt wide.
  static const _dishCacheWidth = 220;

  static final List<ImageProvider> _dishImages = [
    for (final d in _dishes) ResizeImage(d.provider(), width: _dishCacheWidth),
  ];

  @override
  void initState() {
    super.initState();
    _maybeSkipOnboarding();
    _controller
      ..addListener(_onTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _continue();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced = MediaQuery.disableAnimationsOf(context);
    for (final image in _dishImages) {
      unawaited(precacheImage(image, context));
    }
    _controller.duration = _reduced
        ? SplashPage.reducedDuration
        : SplashPage.duration;
    unawaited(_controller.forward());
  }

  /// A light tap when the wordmark lands.
  void _onTick() {
    if (_buzzed || _reduced || _controller.value < _T.wordmarkLands) return;
    _buzzed = true;
    Haptics.light();
  }

  /// Dev shortcut: `--dart-define=SKIP_ONBOARDING=true` lands on Home as a
  /// guest with a demo address (handy for QA and screenshots).
  void _maybeSkipOnboarding() {
    if (!sl<FlavorConfig>().skipOnboarding) return;
    final session = context.read<SessionCubit>();
    if (!session.state.hasCompletedWelcome) session.continueAsGuest();
    if (session.state.needsAddress) {
      session.setAddress(
        const DeliveryAddress(
          id: 'demo',
          line1: '23, Fredrick Avenue',
          line2: 'Peckham SE15 5JT',
          city: 'London',
          country: 'United Kingdom',
          location: GeoPoint(latitude: 51.4740, longitude: -0.0690),
        ),
      );
    }
  }

  void _continue() {
    if (!mounted) return;
    context.go(sl<AppRouter>().launchDestination);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final exit = _reduced ? _T.seg(t, 0.8, 1) : _T.exit(t);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          // The sequence ends on white: switch the status bar before it does.
          value: exit > 0.55
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: AppColors.primary600,
            body: _reduced
                ? _ReducedSplash(
                    t: t,
                    title: l10n.appName.toUpperCase(),
                    tagline: l10n.appTagline,
                  )
                : _Scene(
                    t: t,
                    dishes: _dishImages,
                    title: l10n.appName.toUpperCase(),
                    tagline: l10n.appTagline,
                  ),
          ),
        );
      },
    );
  }
}

/// Timeline of the sequence, as fractions of [SplashPage.duration].
abstract final class _T {
  static double seg(double t, double from, double to, [Curve? curve]) {
    final v = ((t - from) / (to - from)).clamp(0.0, 1.0);
    return curve == null ? v : curve.transform(v);
  }

  /// Mark: 3D flip + settle (0–650 ms).
  static double flip(double t) => seg(t, 0, 0.24, Curves.easeInOutCubic);

  /// Sizzle rings (200–1250 ms).
  static double rings(double t) => seg(t, 0.07, 0.46);

  /// Dish [i] bursting out to its orbit (staggered, 350–1350 ms). Overshoots
  /// a little, like it was flung out of the pan.
  static double dishOut(double t, int i) {
    final start = 0.13 + i * 0.035;
    return seg(t, start, start + 0.24, Curves.easeOutBack);
  }

  /// Letter [i] of [n] dropping in (800–1650 ms).
  static double letter(double t, int i, int n) {
    final start = 0.30 + i * (0.20 / n);
    return seg(t, start, start + 0.14, Curves.easeOutBack);
  }

  /// When the last letter has landed: haptic tick.
  static const wordmarkLands = 0.60;

  /// Tagline (1300–1900 ms).
  static double tagline(double t) => seg(t, 0.48, 0.70, Curves.easeOutCubic);

  /// Zoom-through exit (2050–2700 ms), eased: slow start, fast finish.
  static double exit(double t) => seg(t, 0.76, 1, Curves.easeInCubic);

  /// Linear progress of the exit, for things that must clear out early
  /// (dishes, text, the mark's shadow).
  static double exitLinear(double t) => seg(t, 0.76, 1);
}

/// The full animated composition.
class _Scene extends StatelessWidget {
  const _Scene({
    required this.t,
    required this.dishes,
    required this.title,
    required this.tagline,
  });

  final double t;
  final List<ImageProvider> dishes;
  final String title;
  final String tagline;

  static const _markSize = 112.0;
  static const _dishSize = 62.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final exit = _T.exit(t);
    final exitLinear = _T.exitLinear(t);
    // Dishes are pulled into the mark during the first half of the exit.
    final collapse = _T.seg(exitLinear, 0, 0.5, Curves.easeInCubic);
    final flip = _T.flip(t);
    final center = Offset(size.width / 2, size.height / 2 - 40);

    // Orbit: a tilted ellipse around the mark that slowly turns, and is
    // pulled back into the mark on exit.
    final orbitRx = math.min(size.width * 0.36, 150) * (1 - collapse);
    final orbitRy = orbitRx * 0.34;
    final spin = t * math.pi * 1.1;

    final placed = <({double z, Widget widget})>[];
    for (var i = 0; i < dishes.length; i++) {
      final out = _T.dishOut(t, i);
      if (out <= 0) continue;
      final angle = spin + i * (2 * math.pi / dishes.length);
      final depth = math.sin(angle); // -1 far … 1 near
      final x = center.dx + math.cos(angle) * orbitRx * out;
      final y = center.dy + depth * orbitRy * out - 6;
      final scale = (0.62 + 0.38 * (depth + 1) / 2) * out;
      final d = _dishSize * scale;
      placed.add((
        z: depth,
        widget: Positioned(
          left: x - d / 2,
          top: y - d / 2,
          width: d,
          height: d,
          child: Opacity(
            opacity: (out * (1 - collapse)).clamp(0.0, 1.0),
            child: _Dish(image: dishes[i], dim: (1 - depth) / 2 * 0.45),
          ),
        ),
      ));
    }
    placed.sort((a, b) => a.z.compareTo(b.z));

    // Zoom through the mark's white "plate": big enough for the white dot
    // to cover the screen's diagonal.
    final diagonal = math.sqrt(
      size.width * size.width + size.height * size.height,
    );
    final maxZoom = diagonal / (_markSize * 0.375) * 1.15;
    final zoom = 1 + (maxZoom - 1) * exit;
    final textFade = 1 - _T.seg(exitLinear, 0, 0.3);
    final tagline = _T.tagline(t);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Warm radial glow that opens up behind the mark.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(
                0,
                (center.dy - size.height / 2) / (size.height / 2),
              ),
              radius: 0.55 + 0.35 * _T.rings(t),
              colors: const [AppColors.primary400, AppColors.primary600],
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _EmbersPainter(t: t, fade: 1 - exit),
          ),
        ),
        CustomPaint(
          painter: _RingsPainter(
            t: _T.rings(t),
            center: center,
            from: _markSize * 0.55,
          ),
        ),
        for (final d in placed)
          if (d.z < 0) d.widget,
        Positioned(
          left: center.dx - _markSize / 2,
          top: center.dy - _markSize / 2,
          width: _markSize,
          height: _markSize,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0016)
              ..rotateY(flip * 2 * math.pi)
              ..rotateX(math.sin(flip * math.pi) * 0.25),
            child: Transform.scale(
              scale: zoom * (1 + math.sin(flip * math.pi) * 0.08),
              child: BrandMark(
                size: _markSize,
                shadow: 1 - _T.seg(exitLinear, 0, 0.25),
              ),
            ),
          ),
        ),
        for (final d in placed)
          if (d.z >= 0) d.widget,
        // Wordmark + tagline below the orbit.
        Positioned(
          left: 0,
          right: 0,
          top: center.dy + _markSize / 2 + 64,
          child: Opacity(
            opacity: textFade,
            child: Transform.translate(
              offset: Offset(0, 24 * exitLinear),
              child: Column(
                children: [
                  _Wordmark(text: title, t: t),
                  const SizedBox(height: AppSpacing.sm),
                  Opacity(
                    opacity: tagline,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - tagline)),
                      child: Text(
                        this.tagline,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyLarge.copyWith(
                          color: AppColors.primary100,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2 + 2.4 * (1 - tagline),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // The plate's white fills the screen at the very end, so the hand
        // over to the first (white) screen has no seam.
        IgnorePointer(
          child: Opacity(
            opacity: _T.seg(exit, 0.82, 1),
            child: const ColoredBox(color: AppColors.white),
          ),
        ),
      ],
    );
  }
}

/// "TAVADA EATS": each letter drops in with a little spring and tilt.
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.text, required this.t});

  final String text;
  final double t;

  @override
  Widget build(BuildContext context) {
    final letters = text.characters.toList();
    final style = AppTypography.brandHero.copyWith(fontSize: 40);
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < letters.length; i++)
              _letter(letters[i], _T.letter(t, i, letters.length), i, style),
          ],
        ),
      ),
    );
  }

  static Widget _letter(String letter, double p, int i, TextStyle style) {
    final s = 0.6 + 0.4 * p;
    return Opacity(
      opacity: p.clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..translateByDouble(0, -28 * (1 - p), 0, 1)
          ..rotateZ((1 - p) * (i.isEven ? -0.35 : 0.35))
          ..scaleByDouble(s, s, 1, 1),
        child: Text(letter, style: style),
      ),
    );
  }
}

/// A round dish photo with a white rim and a soft shadow; dishes at the
/// back of the orbit are dimmed by [dim] for depth.
class _Dish extends StatelessWidget {
  const _Dish({required this.image, required this.dim});

  final ImageProvider image;
  final double dim;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary950.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(image: image, fit: BoxFit.cover, gaplessPlayback: true),
            ColoredBox(color: AppColors.primary950.withValues(alpha: dim)),
          ],
        ),
      ),
    );
  }
}

/// Expanding "sizzle" rings around the mark.
class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.t, required this.center, required this.from});

  final double t;
  final Offset center;
  final double from;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    for (var i = 0; i < 3; i++) {
      final p = ((t - i * 0.18) / 0.64).clamp(0.0, 1.0);
      if (p <= 0 || p >= 1) continue;
      final eased = Curves.easeOutCubic.transform(p);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * (1 - eased) + 0.5
        ..color = AppColors.primary100.withValues(alpha: 0.55 * (1 - eased));
      canvas.drawCircle(center, from + eased * 190, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t || old.center != center;
}

typedef _Ember = ({
  double x,
  double start,
  double speed,
  double size,
  double sway,
});

/// Warm embers drifting up like spice sparks from a hot pan.
class _EmbersPainter extends CustomPainter {
  _EmbersPainter({required this.t, required this.fade});

  final double t;
  final double fade;

  static final List<_Ember> _embers = List.generate(26, (i) {
    final r = math.Random(i * 7919 + 13);
    return (
      x: r.nextDouble(),
      start: r.nextDouble(),
      speed: 0.35 + r.nextDouble() * 0.5,
      size: 1.2 + r.nextDouble() * 2.6,
      sway: r.nextDouble() * math.pi * 2,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final appear = ((t - 0.08) / 0.2).clamp(0.0, 1.0) * fade;
    if (appear <= 0) return;
    final paint = Paint();
    for (final e in _embers) {
      final y = (e.start + t * e.speed) % 1.0;
      final life = math.sin(y * math.pi); // fades in and out over its rise
      final dx = math.sin(e.sway + t * 6) * 10;
      final pos = Offset(e.x * size.width + dx, size.height * (1 - y));
      paint
        ..color = AppColors.primary200.withValues(alpha: 0.5 * life * appear)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, e.size);
      canvas.drawCircle(pos, e.size, paint);
    }
  }

  @override
  bool shouldRepaint(_EmbersPainter old) => old.t != t || old.fade != fade;
}

/// Reduced motion: the wordmark fades in under the mark, nothing flies or
/// spins, then a soft fade to white.
class _ReducedSplash extends StatelessWidget {
  const _ReducedSplash({
    required this.t,
    required this.title,
    required this.tagline,
  });

  final double t;
  final String title;
  final String tagline;

  @override
  Widget build(BuildContext context) {
    final text = _T.seg(t, 0.15, 0.55);
    final out = _T.seg(t, 0.8, 1);
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 112),
              const SizedBox(height: AppSpacing.xxl),
              Opacity(
                opacity: text,
                child: Text(
                  title,
                  style: AppTypography.brandHero.copyWith(fontSize: 40),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Opacity(
                opacity: text,
                child: Text(
                  tagline,
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppColors.primary100,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        IgnorePointer(
          child: Opacity(
            opacity: out,
            child: const ColoredBox(color: AppColors.white),
          ),
        ),
      ],
    );
  }
}
