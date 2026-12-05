import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/app/router/app_transitions.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';
import 'package:tavada_eats/shared/widgets/animations/entrance.dart';

void main() {
  GoRouter router(
    Page<void> Function(GoRouterState, Widget) transition,
  ) => GoRouter(
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (_, state) =>
            AppTransitions.fade(state, const Scaffold(body: Text('first'))),
      ),
      GoRoute(
        path: '/next',
        pageBuilder: (_, state) =>
            transition(state, const Scaffold(body: Text('second'))),
      ),
    ],
  );

  Future<GoRouter> pumpRouter(
    WidgetTester tester,
    Page<void> Function(GoRouterState, Widget) transition, {
    bool reduceMotion = false,
  }) async {
    final r = router(transition);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  double dxOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dx;

  testWidgets('pushed screens slide in from the right on Android', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final r = await pumpRouter(tester, AppTransitions.adaptive);

    unawaited(r.push<void>('/next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = dxOf(tester, 'second');
    expect(mid, greaterThan(0), reason: 'still sliding in');
    // The screen underneath glides left (parallax).
    expect(dxOf(tester, 'first'), lessThan(0));

    await tester.pumpAndSettle();
    expect(dxOf(tester, 'second'), 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('modal screens slide up and the screen below stays put', (
    tester,
  ) async {
    final r = await pumpRouter(tester, AppTransitions.modal);

    unawaited(r.push<void>('/next'));
    await tester.pump();
    await tester.pump(AppDurations.modal ~/ 4);
    expect(tester.getTopLeft(find.text('second')).dy, greaterThan(0));
    expect(dxOf(tester, 'first'), 0);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('second')).dy, 0);
  });

  testWidgets('reduced motion replaces movement with a fade', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final r = await pumpRouter(
      tester,
      AppTransitions.adaptive,
      reduceMotion: true,
    );

    unawaited(r.push<void>('/next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(dxOf(tester, 'second'), 0);
    expect(dxOf(tester, 'first'), 0);
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  });

  group('entrance', () {
    testWidgets('animates on first appearance', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: const Text('item').entrance(),
        ),
      );
      expect(find.byType(Animate), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('does not replay for items scrolled into view', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListView.builder(
            controller: controller,
            itemCount: 200,
            itemExtent: 50,
            itemBuilder: (_, i) => Text('item $i').entrance(index: i),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.jumpTo(4000);
      await tester.pump();
      final animated = find.ancestor(
        of: find.text('item 90'),
        matching: find.byType(Animate),
      );
      expect(find.text('item 90'), findsOneWidget);
      expect(animated, findsNothing);
    });

    testWidgets('respects reduced motion', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: const Text('item').entrance(),
          ),
        ),
      );
      expect(find.byType(Animate), findsNothing);
    });
  });
}
