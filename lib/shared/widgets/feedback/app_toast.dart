import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/media/app_icon.dart';

enum ToastType { success, error, info }

/// Frosted floating toast that springs in from the top and tucks back up
/// when it times out (swipe up to dismiss early).
///
/// ```dart
/// AppToast.show(context, 'Added to basket', type: ToastType.success);
/// ```
abstract final class AppToast {
  static OverlayEntry? _current;
  static GlobalKey<_ToastViewState>? _key;
  static Timer? _timer;

  static void show(
    BuildContext context,
    String message, {
    ToastType type = ToastType.info,
    Duration duration = const Duration(milliseconds: 2600),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    dismiss();
    switch (type) {
      case ToastType.success:
        Haptics.success();
      case ToastType.error:
        Haptics.error();
      case ToastType.info:
        Haptics.light();
    }
    final key = GlobalKey<_ToastViewState>();
    final entry = OverlayEntry(
      builder: (_) => _ToastView(
        key: key,
        message: message,
        type: type,
        actionLabel: actionLabel,
        onAction: onAction == null
            ? null
            : () {
                dismiss();
                onAction();
              },
        onSwiped: () => dismiss(animated: false),
      ),
    );
    _current = entry;
    _key = key;
    overlay.insert(entry);
    _timer = Timer(duration, dismiss);
  }

  /// Hides the current toast; [animated] plays the exit before removal.
  static void dismiss({bool animated = true}) {
    _timer?.cancel();
    _timer = null;
    final entry = _current;
    final state = _key?.currentState;
    _current = null;
    _key = null;
    if (entry == null) return;
    void remove() {
      if (entry.mounted) entry.remove();
    }

    if (animated && state != null && state.mounted) {
      unawaited(state.exit().whenComplete(remove));
    } else {
      remove();
    }
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({
    required this.message,
    required this.type,
    required this.onSwiped,
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final ToastType type;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onSwiped;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppDurations.slow,
    reverseDuration: AppDurations.normal,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: AppCurves.spring,
    reverseCurve: AppCurves.accelerate,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.forward());
  }

  Future<void> exit() => _controller.reverse();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top + AppSpacing.sm;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final (icon, tint) = switch (widget.type) {
      ToastType.success => (Assets.icons.checkCircleBold, AppColors.success500),
      ToastType.error => (Assets.icons.dangerCircleLinear, AppColors.error500),
      ToastType.info => (Assets.icons.infoCircleBold, AppColors.primary400),
    };

    final card = DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppRadii.xxlAll,
        boxShadow: AppShadows.xl,
      ),
      child: ClipRRect(
        borderRadius: AppRadii.xxlAll,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: AppBlur.lg, sigmaY: AppBlur.lg),
          child: Material(
            // Graphite in dark mode so the toast lifts off a dark page.
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xEB2C2C30)
                : AppColors.gray950.withValues(alpha: 0.86),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadii.xxlAll,
              side: BorderSide(color: AppColors.white.withValues(alpha: 0.08)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: AppIcon(
                          icon,
                          size: AppSizes.iconMd,
                          color: tint,
                        ),
                      )
                      .animate(delay: AppDurations.instant)
                      .scaleXY(
                        begin: 0.4,
                        end: 1,
                        duration: AppDurations.slow,
                        curve: AppCurves.spring,
                      ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      widget.message,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                  ),
                  if (widget.actionLabel != null)
                    GestureDetector(
                      onTap: widget.onAction,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.md),
                        child: Text(
                          widget.actionLabel!,
                          style: AppTypography.labelLarge.copyWith(
                            color: AppColors.primary300,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Positioned(
      top: top,
      left: AppSpacing.gutter,
      right: AppSpacing.gutter,
      child: SafeArea(
        bottom: false,
        top: false,
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Dismissible(
            key: const ValueKey('toast'),
            direction: DismissDirection.up,
            onDismissed: (_) => widget.onSwiped(),
            child: AnimatedBuilder(
              animation: _curve,
              builder: (context, child) {
                final t = _curve.value;
                return Opacity(
                  opacity: _controller.value,
                  child: reduceMotion
                      ? child
                      : FractionalTranslation(
                          translation: Offset(0, (t - 1) * 0.6),
                          child: Transform.scale(
                            scale: 0.94 + 0.06 * t,
                            alignment: Alignment.topCenter,
                            child: child,
                          ),
                        ),
                );
              },
              child: card,
            ),
          ),
        ),
      ),
    );
  }
}
