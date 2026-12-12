import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:tavada_eats/core/l10n/gen/app_localizations.dart';
import 'package:tavada_eats/core/theme/app_typography.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';
import 'package:tavada_eats/shared/widgets/feedback/sizzle_loader.dart';

/// Sphere diameter / spacing presets for [AppLoader].
enum AppLoaderSize {
  /// Inside buttons and inline next to text (fits a 30pt button).
  small(7, 4.5),

  /// Default: cards, sections, list footers.
  medium(12, 7),

  /// Full-screen / page-level loading.
  large(17, 10);

  const AppLoaderSize(this.sphere, this.gap);

  /// Sphere diameter at rest.
  final double sphere;

  /// Horizontal gap between spheres.
  final double gap;

  /// How high a sphere jumps above its resting position.
  double get bounce => sphere * 1.15;

  /// Total box the loader occupies (constant, so it never shifts layout).
  Size get extent =>
      Size(sphere * 3 + gap * 2 + sphere * 0.5, bounce + sphere * 1.35);
}

/// Colour treatment of the spheres.
enum AppLoaderTone {
  /// Warm brand trio (gold → orange → ember) for light surfaces.
  brand,

  /// Pearly cream spheres for filled / dark surfaces (primary buttons,
  /// dark pills, imagery).
  onDark,
}

/// The app's loading glyph: three glossy 3D spheres that hop in a wave.
///
/// Each sphere is shaded with a radial gradient, carries a specular
/// highlight and a soft contact shadow that shrinks and fades as it rises.
/// Squash-and-stretch on impact plus a slight depth scale at the apex sell
/// the volume. With "reduce motion" on, the spheres stay grounded and only
/// breathe gently.
///
/// ```dart
/// const Center(child: AppLoader(size: AppLoaderSize.large))
/// AppLoader(size: AppLoaderSize.small, tone: AppLoaderTone.onDark)
/// ```
class AppLoader extends StatefulWidget {
  const AppLoader({
    super.key,
    this.size = AppLoaderSize.medium,
    this.tone = AppLoaderTone.brand,
    this.color,
    this.semanticLabel,
    this.value,
  });

  const AppLoader.small({
    super.key,
    this.tone = AppLoaderTone.brand,
    this.color,
    this.semanticLabel,
    this.value,
  }) : size = AppLoaderSize.small;

  const AppLoader.large({
    super.key,
    this.tone = AppLoaderTone.brand,
    this.color,
    this.semanticLabel,
    this.value,
  }) : size = AppLoaderSize.large;

  final AppLoaderSize size;
  final AppLoaderTone tone;

  /// Tints all three spheres from a single hue instead of [tone]'s palette.
  final Color? color;

  /// Screen-reader label; defaults to the localized "Loading".
  final String? semanticLabel;

  /// Determinate mode (0–1): the spheres pop in one after another and rest
  /// on the ground instead of bouncing — used while pulling to refresh.
  final double? value;

  /// Full bounce cycle of one sphere.
  static const period = Duration(milliseconds: 1250);

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppLoader.period,
  );
  bool? _reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce == _reduceMotion) return;
    _reduceMotion = reduce;
    _controller
      ..stop()
      ..duration = reduce
          ? const Duration(milliseconds: 1800)
          : AppLoader.period;
    _syncTicker();
  }

  @override
  void didUpdateWidget(AppLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value == null) != (widget.value == null)) _syncTicker();
  }

  void _syncTicker() {
    if (widget.value != null) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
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
      child: RepaintBoundary(
        child: CustomPaint(
          size: widget.size.extent,
          painter: _BubblePainter(
            progress: _controller,
            size: widget.size,
            palette: _Palette.resolve(widget.tone, widget.color),
            reduceMotion: _reduceMotion ?? false,
            value: widget.value,
          ),
        ),
      ),
    );
  }
}

/// Centered, page-level loading state with an optional caption. At the
/// default large size it shows the [SizzleLoader] (a looping mini splash);
/// smaller sizes use the bubble [AppLoader]. Fades in after a short beat so
/// fast loads never flash it.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({
    super.key,
    this.message,
    this.size = AppLoaderSize.large,
    this.delay = const Duration(milliseconds: 120),
  });

  final String? message;
  final AppLoaderSize size;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    return Center(
      child:
          Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (size == AppLoaderSize.large)
                    const SizzleLoader()
                  else
                    AppLoader(size: size),
                  if (message != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      message!,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.gray500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              )
              .animate(delay: delay)
              .fadeIn(duration: AppDurations.normal, curve: AppCurves.standard)
              .scaleXY(
                begin: 0.92,
                end: 1,
                duration: AppDurations.slow,
                curve: AppCurves.emphasized,
              ),
    );
  }
}

@immutable
class _Palette {
  const _Palette(this.spheres, this.shadow, {required this.glossy});

  factory _Palette.resolve(AppLoaderTone tone, Color? color) {
    if (color != null) {
      return _Palette(
        [
          Color.lerp(color, AppColors.white, 0.28)!,
          color,
          Color.lerp(color, AppColors.black, 0.18)!,
        ],
        const Color(0x38101828),
        glossy: true,
      );
    }
    return switch (tone) {
      AppLoaderTone.brand => const _Palette(
        [AppColors.gold400, AppColors.primary500, AppColors.primary700],
        Color(0x40461204),
        glossy: true,
      ),
      AppLoaderTone.onDark => const _Palette(
        [AppColors.white, Color(0xFFFFF4EA), AppColors.primary100],
        Color(0x47000000),
        glossy: false,
      ),
    };
  }

  final List<Color> spheres;
  final Color shadow;

  /// Brand spheres get a strong specular; pearly ones a softer sheen.
  final bool glossy;

  @override
  bool operator ==(Object other) =>
      other is _Palette &&
      other.shadow == shadow &&
      other.glossy == glossy &&
      other.spheres.length == spheres.length &&
      Iterable<int>.generate(
        spheres.length,
      ).every((i) => other.spheres[i] == spheres[i]);

  @override
  int get hashCode => Object.hash(Object.hashAll(spheres), shadow, glossy);
}

/// Pose of one sphere for a given moment of its cycle.
class _Pose {
  const _Pose({
    required this.lift,
    required this.scaleX,
    required this.scaleY,
    required this.depth,
  });

  factory _Pose.bounce(double phase) {
    // 72 % of the cycle airborne (gravity parabola), 28 % in contact
    // (squash then recover).
    const air = 0.72;
    if (phase < air) {
      final u = phase / air;
      final lift = 4 * u * (1 - u);
      // Stretch along the direction of travel, strongest mid-flight and
      // easing to zero at contact so the hand-off to squash is seamless.
      final stretch = 0.5 * lift * (1 - lift);
      return _Pose(
        lift: lift,
        scaleX: 1 - stretch * 0.55,
        scaleY: 1 + stretch,
        depth: 1 + 0.09 * lift,
      );
    }
    final u = (phase - air) / (1 - air);
    final squash = math.sin(u * math.pi);
    return _Pose(
      lift: 0,
      scaleX: 1 + 0.2 * squash,
      scaleY: 1 - 0.24 * squash,
      depth: 1,
    );
  }

  /// Determinate pop-in: [t] 0 → hidden, 1 → fully grown (overshoots).
  factory _Pose.appear(double t) => _Pose(
    lift: 0,
    scaleX: 1,
    scaleY: 1,
    depth: Curves.easeOutBack.transform(t.clamp(0.0, 1.0)),
  );

  factory _Pose.breathe(double phase) {
    final wave = (1 - math.cos(phase * math.pi * 2)) / 2;
    return _Pose(
      lift: 0,
      scaleX: 1 + 0.06 * wave,
      scaleY: 1 + 0.06 * wave,
      depth: 1,
    );
  }

  /// 0 = resting on the ground, 1 = apex.
  final double lift;
  final double scaleX;
  final double scaleY;

  /// Overall scale from moving toward the viewer at the apex.
  final double depth;
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({
    required this.progress,
    required this.size,
    required this.palette,
    required this.reduceMotion,
    this.value,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final AppLoaderSize size;
  final _Palette palette;
  final bool reduceMotion;
  final double? value;

  static const _stagger = 0.14;

  @override
  void paint(Canvas canvas, Size box) {
    final d = size.sphere;
    final r = d / 2;
    final groundY = size.bounce + d;
    final rowWidth = d * 3 + size.gap * 2;
    final startX = (box.width - rowWidth) / 2 + r;

    final fill = value;
    final poses = List.generate(3, (i) {
      if (fill != null) return _Pose.appear(fill * 2.2 - i * 0.6);
      final phase = (progress.value - i * _stagger) % 1.0;
      return reduceMotion ? _Pose.breathe(phase) : _Pose.bounce(phase);
    });

    // Contact shadows first so no sphere is ever painted under one.
    for (var i = 0; i < 3; i++) {
      final pose = poses[i];
      if (pose.depth <= 0) continue;
      final cx = startX + i * (d + size.gap);
      final presence = pose.depth.clamp(0.0, 1.0);
      final spread = (1 - 0.5 * pose.lift) * pose.scaleX * presence;
      final shadowPaint = Paint()
        ..color = palette.shadow.withValues(
          alpha: palette.shadow.a * (1 - 0.7 * pose.lift) * presence,
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          d * (0.07 + 0.12 * pose.lift),
        );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, groundY + d * 0.05),
          width: d * 0.95 * spread,
          height: d * 0.24 * (1 - 0.35 * pose.lift),
        ),
        shadowPaint,
      );
    }

    for (var i = 0; i < 3; i++) {
      final pose = poses[i];
      if (pose.depth <= 0) continue;
      final cx = startX + i * (d + size.gap);
      final sx = pose.scaleX * pose.depth;
      final sy = pose.scaleY * pose.depth;
      // Bottom stays planted on the ground while squashing.
      final cy = groundY - r * sy - pose.lift * size.bounce;
      canvas
        ..save()
        ..translate(cx, cy)
        ..scale(sx, sy);
      _paintSphere(canvas, r, palette.spheres[i % palette.spheres.length]);
      canvas.restore();
    }
  }

  void _paintSphere(Canvas canvas, double r, Color base) {
    final light = Color.lerp(base, AppColors.white, 0.6)!;
    final deep = Color.lerp(base, AppColors.primary950, 0.42)!;
    final body = Paint()
      ..shader = ui.Gradient.radial(
        Offset(-r * 0.35, -r * 0.42),
        r * 1.55,
        [light, base, deep],
        const [0, 0.48, 1],
      );
    canvas.drawCircle(Offset.zero, r, body);

    // Bounce light from the ground on the lower rim.
    final rim = Paint()
      ..shader = ui.Gradient.radial(
        Offset(r * 0.15, r * 1.05),
        r * 0.9,
        [AppColors.white.withValues(alpha: 0.32), const Color(0x00FFFFFF)],
      );
    canvas.drawCircle(Offset.zero, r, rim);

    // Specular highlight: a soft glow plus a crisp hot spot.
    final glow = Paint()
      ..color = AppColors.white.withValues(alpha: palette.glossy ? 0.75 : 0.9)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12);
    canvas
      ..save()
      ..translate(-r * 0.34, -r * 0.44)
      ..rotate(-math.pi / 5)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 0.62, height: r * 0.36),
        glow,
      )
      ..restore();
    if (palette.glossy) {
      canvas.drawCircle(
        Offset(-r * 0.42, -r * 0.5),
        r * 0.1,
        Paint()..color = AppColors.white.withValues(alpha: 0.95),
      );
    }
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.progress != progress ||
      old.size != size ||
      old.palette != palette ||
      old.reduceMotion != reduceMotion ||
      old.value != value;
}
