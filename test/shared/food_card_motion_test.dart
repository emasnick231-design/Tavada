import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/features/catalog/presentation/widgets/dish_widgets.dart';
import 'package:tavada_eats/features/catalog/presentation/widgets/restaurant_card.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

import '../helpers/helpers.dart';

void main() {
  testWidgets('loading cards show the shimmer wave, not a grey icon box', (
    tester,
  ) async {
    await tester.pumpApp(
      AppSkeleton(
        enabled: true,
        child: Column(
          children: [
            RestaurantCard.placeholder(width: 300),
            DishCard.placeholder(),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LoadingShimmer), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pressing a card leans it towards the finger, then it springs '
      'back', (tester) async {
    var taps = 0;
    await tester.pumpApp(
      Center(
        child: PressableScale(
          onTap: () => taps++,
          tilt: 0.08,
          child: const SizedBox(width: 200, height: 120),
        ),
      ),
    );
    Matrix4 lean() => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byType(PressableScale),
                matching: find.byType(Transform),
              )
              .last,
        )
        .transform;

    final card = tester.getRect(find.byType(SizedBox).last);
    final gesture = await tester.startGesture(
      card.topRight + const Offset(-4, 4),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(lean().isIdentity(), isFalse);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    // Back to flat (only the perspective entry remains).
    expect(lean().getRotation().isIdentity(), isTrue);
  });

  testWidgets('reduced motion: no lean', (tester) async {
    await tester.pumpApp(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Center(
          child: PressableScale(
            onTap: () {},
            tilt: 0.08,
            child: const SizedBox(width: 200, height: 120),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PressableScale)) + const Offset(80, -40),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final transforms = find.descendant(
      of: find.byType(PressableScale),
      matching: find.byWidgetPredicate(
        (w) => w is Transform && !w.transform.getRotation().isIdentity(),
      ),
    );
    expect(transforms, findsNothing);
    await gesture.up();
  });

  group('DepthImage', () {
    const photo = 'assets/images/restaurants/suya_palace.jpg';
    Widget card() => const SizedBox(
      width: 300,
      height: 140,
      child: DepthImage(
        photo,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    );

    testWidgets('drifts with the scroll (parallax) inside a list', (
      tester,
    ) async {
      await tester.pumpApp(
        ListView(
          children: [for (var i = 0; i < 6; i++) Center(child: card())],
        ),
      );
      expect(find.byType(Flow), findsWidgets);
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('sits still outside a scroll view and with reduced motion', (
      tester,
    ) async {
      await tester.pumpApp(Center(child: card()));
      expect(find.byType(Flow), findsNothing);

      await tester.pumpApp(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ListView(children: [card()]),
        ),
      );
      expect(find.byType(Flow), findsNothing);
      expect(find.byType(AppImage), findsOneWidget);
    });
  });
}
