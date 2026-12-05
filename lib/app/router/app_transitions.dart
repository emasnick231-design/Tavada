import 'package:animations/animations.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPage, CupertinoRouteTransitionMixin;
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';

/// Page transitions used by the router.
///
/// Every screen opens with motion that matches what it is:
///
/// * [adaptive] — default for pushed screens: native Cupertino slide with
///   edge swipe-back on iOS; an Instagram-style full slide from the right
///   (the screen underneath glides left and dims) everywhere else.
/// * [modal] — screens that feel like sheets (dish details, chat, top-up):
///   slide up on a damped spring, close with "×".
/// * [fadeThrough] — in-place swaps (search opening over the search bar).
/// * [scale] — celebratory/standalone moments (order placed).
/// * [fade] — quiet cross-fades (splash → welcome).
/// * [root] — the tab shell appearing after launch / onboarding.
///
/// All of them fall back to a plain cross-fade when the OS asks to reduce
/// motion.
abstract final class AppTransitions {
  static Page<T> adaptive<T>(GoRouterState state, Widget child) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoPage<T>(
        key: state.pageKey,
        name: state.name,
        arguments: state.extra,
        child: child,
      );
    }
    return slide<T>(state, child);
  }

  /// Full-width horizontal push with parallax (non-iOS default).
  static Page<T> slide<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.slide,
        child: child,
      );

  static Page<T> modal<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.modal,
        child: child,
      );

  static Page<T> fadeThrough<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.fadeThrough,
        child: child,
      );

  static Page<T> scale<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.scale,
        child: child,
      );

  static Page<T> fade<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.fade,
        child: child,
      );

  static Page<T> root<T>(GoRouterState state, Widget child) =>
      AppTransitionPage<T>.fromState(
        state,
        kind: AppTransitionKind.root,
        child: child,
      );

  static Page<T> none<T>(GoRouterState state, Widget child) =>
      NoTransitionPage<T>(
        key: state.pageKey,
        name: state.name,
        arguments: state.extra,
        child: child,
      );
}

enum AppTransitionKind {
  /// Horizontal push (Android / desktop / web).
  slide,

  /// Slide-up, full-screen dialog.
  modal,

  /// Material fade-through.
  fadeThrough,

  /// Fade + zoom in.
  scale,

  /// Cross-fade.
  fade,

  /// Fade + subtle zoom for the app shell.
  root;

  Duration get duration => switch (this) {
    slide => AppDurations.page,
    modal => AppDurations.modal,
    fadeThrough => AppDurations.page,
    scale => AppDurations.slow,
    fade => AppDurations.slow,
    root => AppDurations.slow,
  };

  Duration get reverseDuration => switch (this) {
    slide => AppDurations.pageReverse,
    modal => AppDurations.modalReverse,
    _ => AppDurations.normal,
  };
}

/// go_router page backed by [_AppPageRoute].
///
/// Unlike `CustomTransitionPage`, the route decides which *next* routes it
/// reacts to: the screen underneath only glides aside for a horizontal push,
/// and stays put under sheets, fades and modals.
class AppTransitionPage<T> extends Page<T> {
  const AppTransitionPage({
    required this.child,
    required this.kind,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  AppTransitionPage.fromState(
    GoRouterState state, {
    required Widget child,
    required AppTransitionKind kind,
  }) : this(
         key: state.pageKey,
         name: state.name,
         arguments: state.extra,
         kind: kind,
         child: child,
       );

  final Widget child;
  final AppTransitionKind kind;

  @override
  Route<T> createRoute(BuildContext context) => _AppPageRoute<T>(this);
}

class _AppPageRoute<T> extends PageRoute<T> {
  _AppPageRoute(AppTransitionPage<T> page) : super(settings: page);

  AppTransitionPage<T> get _page => settings as AppTransitionPage<T>;
  AppTransitionKind get _kind => _page.kind;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => _kind == AppTransitionKind.modal;

  @override
  Duration get transitionDuration => _kind.duration;

  @override
  Duration get reverseTransitionDuration => _kind.reverseDuration;

  /// Glide aside only for horizontal pushes (ours or the native iOS one).
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      (nextRoute is _AppPageRoute &&
          nextRoute._kind == AppTransitionKind.slide) ||
      (nextRoute is CupertinoRouteTransitionMixin &&
          !nextRoute.fullscreenDialog);

  CurvedAnimation? _curved;
  CurvedAnimation? _curvedSecondary;

  Animation<double> _primary(Animation<double> animation) {
    if (_curved?.parent != animation) {
      _curved?.dispose();
      final (curve, reverse) = switch (_kind) {
        AppTransitionKind.slide => (AppCurves.page, AppCurves.page.flipped),
        AppTransitionKind.modal => (AppCurves.sheet, AppCurves.sheet.flipped),
        _ => (AppCurves.emphasized, AppCurves.standard.flipped),
      };
      _curved = CurvedAnimation(
        parent: animation,
        curve: curve,
        reverseCurve: reverse,
      );
    }
    return _curved!;
  }

  Animation<double> _secondary(Animation<double> secondaryAnimation) {
    // The finger drives an iOS swipe-back: follow it 1:1.
    if (navigator?.userGestureInProgress ?? false) return secondaryAnimation;
    if (_curvedSecondary?.parent != secondaryAnimation) {
      _curvedSecondary?.dispose();
      _curvedSecondary = CurvedAnimation(
        parent: secondaryAnimation,
        curve: AppCurves.page,
        reverseCurve: AppCurves.page.flipped,
      );
    }
    return _curvedSecondary!;
  }

  @override
  void dispose() {
    _curved?.dispose();
    _curvedSecondary?.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: _page.child,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Same widget structure either way, so toggling the OS setting never
    // rebuilds the page from scratch.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final primary = reduceMotion
        ? kAlwaysCompleteAnimation
        : _primary(animation);
    final secondary = reduceMotion
        ? kAlwaysDismissedAnimation
        : _secondary(secondaryAnimation);

    final entering = switch (_kind) {
      AppTransitionKind.slide => _SlideIn(
        animation: primary,
        from: const Offset(1, 0),
        shadow: true,
        child: child,
      ),
      AppTransitionKind.modal => _SlideIn(
        animation: primary,
        from: const Offset(0, 1),
        shadow: false,
        child: child,
      ),
      AppTransitionKind.fadeThrough => FadeThroughTransition(
        animation: primary,
        secondaryAnimation: kAlwaysDismissedAnimation,
        fillColor: Colors.transparent,
        child: child,
      ),
      AppTransitionKind.scale => _FadeScale(
        animation: primary,
        begin: 0.92,
        child: child,
      ),
      AppTransitionKind.root => _FadeScale(
        animation: primary,
        begin: 0.97,
        child: child,
      ),
      AppTransitionKind.fade => FadeTransition(
        opacity: primary,
        child: child,
      ),
    };

    return FadeTransition(
      // Reduced motion: a plain cross-fade replaces every movement.
      opacity: reduceMotion ? animation : kAlwaysCompleteAnimation,
      child: _ParallaxOut(animation: secondary, child: entering),
    );
  }
}

/// Incoming screen sliding in from [from] (fractions of its size).
class _SlideIn extends StatelessWidget {
  const _SlideIn({
    required this.animation,
    required this.from,
    required this.shadow,
    required this.child,
  });

  final Animation<double> animation;
  final Offset from;
  final bool shadow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: animation.drive(Tween(begin: from, end: Offset.zero)),
      // The boundary keeps the edge shadow from repainting every frame:
      // the slide only moves the cached layer.
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: shadow
                ? [
                    BoxShadow(
                      color: AppShadows.ink.withValues(alpha: 0.10),
                      blurRadius: 24,
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// The screen underneath a push: glides a third of the way left and dims a
/// touch, like iOS and Instagram.
class _ParallaxOut extends StatelessWidget {
  const _ParallaxOut({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: animation.drive(
        Tween(begin: Offset.zero, end: const Offset(-0.3, 0)),
      ),
      child: DecoratedBoxTransition(
        position: DecorationPosition.foreground,
        decoration: animation.drive(
          DecorationTween(
            begin: const BoxDecoration(color: Color(0x00000000)),
            end: BoxDecoration(
              color: AppShadows.ink.withValues(alpha: 0.08),
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _FadeScale extends StatelessWidget {
  const _FadeScale({
    required this.animation,
    required this.begin,
    required this.child,
  });

  final Animation<double> animation;
  final double begin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: const Interval(0, 0.6))),
      child: ScaleTransition(
        scale: animation.drive(Tween(begin: begin, end: 1)),
        child: child,
      ),
    );
  }
}
