import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/shared/widgets/feedback/app_loader.dart';

/// Pull-to-refresh with the bubble loader instead of Material's spinner.
///
/// Drop-in for [RefreshIndicator]: while pulling, the three spheres pop in
/// one by one inside a floating pill; once armed a haptic tick fires, and
/// during the refresh they bounce until [onRefresh] completes.
class AppRefreshIndicator extends StatefulWidget {
  const AppRefreshIndicator({
    required this.onRefresh,
    required this.child,
    super.key,
    this.edgeOffset = 0,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  /// Distance from the top of this widget at which the pill rests.
  final double edgeOffset;

  @override
  State<AppRefreshIndicator> createState() => _AppRefreshIndicatorState();
}

class _AppRefreshIndicatorState extends State<AppRefreshIndicator> {
  /// Pull distance as a fraction of the arming threshold (≥ 1 → armed).
  final _pull = ValueNotifier<double>(0);
  RefreshIndicatorStatus? _status;
  bool _tracking = false;
  double _dragOffset = 0;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  // Mirrors RefreshIndicator's own bookkeeping: armed once the drag covers
  // a sixth of the viewport (25 % extent ÷ 1.5 size-factor limit).
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollStartNotification &&
        n.dragDetails != null &&
        n.metrics.extentBefore == 0) {
      _tracking = true;
      _dragOffset = 0;
    } else if (_tracking && n is ScrollUpdateNotification) {
      _dragOffset -= n.scrollDelta ?? 0;
    } else if (_tracking && n is OverscrollNotification) {
      _dragOffset -= n.overscroll;
    } else if (n is ScrollEndNotification) {
      _tracking = false;
      _dragOffset = 0;
    }
    final threshold = n.metrics.viewportDimension / 6;
    _pull.value = threshold <= 0
        ? 0
        : (_dragOffset / threshold).clamp(0.0, 1.0);
    return false;
  }

  void _onStatus(RefreshIndicatorStatus? status) {
    if (status == RefreshIndicatorStatus.armed &&
        _status != RefreshIndicatorStatus.armed) {
      Haptics.selection();
    }
    setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final refreshing =
        _status == RefreshIndicatorStatus.snap ||
        _status == RefreshIndicatorStatus.refresh;
    final dragging =
        _status == RefreshIndicatorStatus.drag ||
        _status == RefreshIndicatorStatus.armed;
    return Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _onStatus,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
        Positioned(
          top: widget.edgeOffset + AppSpacing.md,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: _pull,
              builder: (context, pull, _) {
                final target = refreshing ? 1.0 : (dragging ? pull : 0.0);
                return TweenAnimationBuilder<double>(
                  tween: Tween(end: target),
                  duration: dragging ? Duration.zero : AppDurations.normal,
                  curve: AppCurves.emphasized,
                  builder: (context, t, _) {
                    if (t <= 0.001) return const SizedBox.shrink();
                    return Center(
                      child: Opacity(
                        opacity: t.clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, (t - 1) * AppSpacing.xxxl),
                          child: Transform.scale(
                            scale: 0.7 + 0.3 * t,
                            child: _Pill(
                              value: refreshing ? null : pull,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadii.pillAll,
        border: Border.all(color: colors.border),
        boxShadow: AppShadows.lg,
      ),
      child: AppLoader(value: value),
    );
  }
}
