import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/network/network_info.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/shared/widgets/layout/frosted.dart';

/// App-wide connectivity notice (mounted in `MaterialApp.builder`).
///
/// A frosted-glass capsule springs out of the Dynamic Island area when the
/// device goes offline, with a pulsing wifi glyph. When connectivity returns
/// the glyph morphs into a check, the glass warms to green, and the capsule
/// springs back up after a moment. It never intercepts touches.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({required this.child, super.key});

  final Widget child;

  /// How long "Back online" stays before tucking itself away.
  static const backOnlineHold = Duration(milliseconds: 2200);

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner>
    with TickerProviderStateMixin {
  StreamSubscription<bool>? _sub;
  Timer? _hideTimer;
  bool _online = true;

  /// Whether the capsule should be on screen.
  bool _visible = false;

  /// 0 hidden → 1 shown. Unbounded so the spring can overshoot.
  late final AnimationController _presence = AnimationController.unbounded(
    vsync: this,
  );

  /// 0 offline (wifi-off) → 1 back online (check).
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: AppDurations.slower,
  );

  /// Idle "searching" pulse while offline.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  static const _showSpring = SpringDescription(
    mass: 1,
    stiffness: 340,
    damping: 22,
  );
  static const _hideSpring = SpringDescription(
    mass: 1,
    stiffness: 260,
    damping: 32,
  );

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    final network = sl<NetworkInfo>();
    _sub = network.onStatusChange.listen(_onStatus);
    // The stream only reports changes: catch a cold start without network.
    unawaited(
      network.isConnected
          .then((online) {
            if (mounted && !online && _online) _onStatus(false);
          })
          .catchError((Object _) {}),
    );
  }

  void _onStatus(bool online) {
    if (!mounted || online == _online) return;
    _hideTimer?.cancel();
    setState(() => _online = online);
    if (online) {
      // Only celebrate a reconnection the user actually saw.
      if (!_visible) return;
      Haptics.success();
      unawaited(_morph.forward());
      _pulse.stop();
      _hideTimer = Timer(OfflineBanner.backOnlineHold, _hide);
    } else {
      Haptics.light();
      _morph.value = 0;
      if (!_reduceMotion) unawaited(_pulse.repeat());
      _show();
    }
  }

  void _show() {
    _visible = true;
    if (_reduceMotion) {
      unawaited(_presence.animateTo(1, duration: AppDurations.normal));
      return;
    }
    unawaited(
      _presence.animateWith(
        SpringSimulation(_showSpring, _presence.value, 1, _presence.velocity),
      ),
    );
  }

  void _hide() {
    if (!mounted) return;
    _visible = false;
    if (_reduceMotion) {
      unawaited(_presence.animateTo(0, duration: AppDurations.normal));
      return;
    }
    unawaited(
      _presence.animateWith(
        SpringSimulation(_hideSpring, _presence.value, 0, _presence.velocity)
          ..tolerance = const Tolerance(distance: 0.002, velocity: 0.01),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _hideTimer?.cancel();
    _presence.dispose();
    _morph.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          // The banner sits above the Navigator (MaterialApp.builder), so it
          // has no Material ancestor: give its text the app's text style
          // instead of Flutter's yellow-underlined fallback.
          child: Material(
            type: MaterialType.transparency,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _presence,
                builder: (context, child) {
                  final p = _presence.value;
                  if (p <= 0.001 && !_visible) return const SizedBox.shrink();
                  // Emerges from the island: small and tucked up → full size.
                  final rise = (1 - p) * (top + AppSpacing.xxxl);
                  return Padding(
                    padding: EdgeInsets.only(
                      top: math.max(top, AppSpacing.sm) + AppSpacing.xs,
                    ),
                    child: Transform.translate(
                      offset: Offset(0, -rise),
                      child: Transform.scale(
                        scaleX: lerpDouble(0.45, 1, p),
                        scaleY: lerpDouble(0.7, 1, p),
                        alignment: Alignment.topCenter,
                        child: Opacity(
                          opacity: (p * 1.8).clamp(0.0, 1.0),
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
                child: Center(
                  child: _Capsule(
                    online: _online,
                    morph: _morph,
                    pulse: _pulse,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({
    required this.online,
    required this.morph,
    required this.pulse,
  });

  final bool online;
  final Animation<double> morph;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Island-dark glass in light mode; a lifted graphite in dark mode so it
    // still separates from a black background.
    final offlineTint = dark
        ? AppColors.gray800.withValues(alpha: 0.82)
        : AppColors.gray950.withValues(alpha: 0.84);
    final onlineTint = Color.lerp(
      AppColors.success700,
      AppColors.gray950,
      dark ? 0.15 : 0.25,
    )!.withValues(alpha: 0.88);
    final maxWidth = math.min<double>(
      MediaQuery.sizeOf(context).width - AppSpacing.gutter * 2,
      360,
    );

    return Semantics(
      container: true,
      liveRegion: true,
      label: online ? l10n.backOnlineBanner : l10n.offlineBanner,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: AnimatedBuilder(
            animation: morph,
            builder: (context, child) {
              final m = AppCurves.standard.transform(morph.value);
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: AppRadii.pillAll,
                  boxShadow: [
                    ...AppShadows.xl,
                    BoxShadow(
                      color: AppColors.success500.withValues(alpha: 0.3 * m),
                      offset: const Offset(0, 8),
                      blurRadius: 24,
                      spreadRadius: -6,
                    ),
                  ],
                ),
                child: Frosted(
                  tint: Color.lerp(offlineTint, onlineTint, m)!,
                  borderRadius: AppRadii.pillAll,
                  child: child!,
                ),
              );
            },
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: AppRadii.pillAll,
                border: Border.all(
                  color: AppColors.white.withValues(alpha: 0.1),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: AnimatedSize(
                duration: AppDurations.normal,
                curve: AppCurves.emphasized,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StatusGlyph(morph: morph, pulse: pulse),
                    const SizedBox(width: AppSpacing.md),
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: AppDurations.normal,
                        switchInCurve: AppCurves.emphasized,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.25),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: AlignmentDirectional.centerStart,
                          children: [...previous, ?current],
                        ),
                        child: _Message(
                          key: ValueKey(online),
                          title: online
                              ? l10n.backOnlineBanner
                              : l10n.offlineBannerTitle,
                          message: online
                              ? l10n.backOnlineBannerMessage
                              : l10n.offlineBannerMessage,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.message, super.key});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelLarge.copyWith(
            color: AppColors.white,
            height: 1.25,
          ),
        ),
        Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelMedium.copyWith(
            color: AppColors.white.withValues(alpha: 0.68),
            fontWeight: FontWeight.w500,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

/// 32pt disc that shows a pulsing wifi-off glyph and morphs into a check.
class _StatusGlyph extends StatelessWidget {
  const _StatusGlyph({required this.morph, required this.pulse});

  final Animation<double> morph;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(32),
        painter: _GlyphPainter(morph: morph, pulse: pulse),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({required this.morph, required this.pulse})
    : super(repaint: Listenable.merge([morph, pulse]));

  final Animation<double> morph;
  final Animation<double> pulse;

  static double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final t = morph.value;
    final p = pulse.value;

    // Out-going wifi glyph (0 → 0.45) and in-coming check (0.35 → 1).
    final wifiOut = Curves.easeIn.transform(_seg(t, 0, 0.45));
    final checkIn = _seg(t, 0.35, 1);
    final discPop = Curves.easeOutBack.transform(_seg(t, 0.3, 0.8));

    // "Searching" ring breathing out of the disc while offline (it sits
    // behind the disc, so it only shows once it grows past the rim).
    if (t < 1) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.error300.withValues(
          alpha: 0.45 * (1 - p) * (1 - wifiOut),
        );
      canvas.drawCircle(c, r * (0.82 + 0.3 * p), ring);
    }

    // Disc: warm red glass offline → solid success green.
    final discColor = Color.lerp(
      AppColors.error500.withValues(alpha: 0.22),
      AppColors.success500,
      Curves.easeOut.transform(_seg(t, 0.25, 0.7)),
    )!;
    canvas.drawCircle(
      c,
      r * (t < 0.3 ? 1 : lerpDouble(0.86, 1, discPop)!),
      Paint()..color = discColor,
    );

    if (wifiOut < 1) _paintWifiOff(canvas, c, r, p, 1 - wifiOut);
    if (checkIn > 0) {
      _paintCheck(canvas, c, r, Curves.easeOutCubic.transform(checkIn));
    }
  }

  void _paintWifiOff(
    Canvas canvas,
    Offset c,
    double r,
    double pulse,
    double opacity,
  ) {
    final base = Offset(c.dx, c.dy + r * 0.38);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.13;
    // Arcs light up one after another, like a radio searching for signal.
    for (var i = 0; i < 3; i++) {
      final radius = r * (0.28 + i * 0.22);
      final wave = math.max(0, math.sin((pulse - i * 0.18) * math.pi * 2));
      stroke.color = AppColors.white.withValues(
        alpha: opacity * (0.35 + 0.45 * wave),
      );
      canvas.drawArc(
        Rect.fromCircle(center: base, radius: radius),
        -math.pi * 0.75,
        math.pi * 0.5,
        false,
        stroke,
      );
    }
    canvas.drawCircle(
      base,
      r * 0.09,
      Paint()..color = AppColors.white.withValues(alpha: opacity),
    );
    // The slash retracts first as the connection comes back.
    final slash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.14
      ..color = AppColors.error300.withValues(alpha: opacity);
    final from = Offset(c.dx - r * 0.5, c.dy - r * 0.5);
    final to = Offset(c.dx + r * 0.5, c.dy + r * 0.5);
    canvas.drawLine(from, Offset.lerp(from, to, opacity)!, slash);
  }

  void _paintCheck(Canvas canvas, Offset c, double r, double progress) {
    final path = Path()
      ..moveTo(c.dx - r * 0.38, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.1, c.dy + r * 0.3)
      ..lineTo(c.dx + r * 0.42, c.dy - r * 0.28);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = r * 0.16
        ..color = AppColors.white,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.morph != morph || old.pulse != pulse;
}
