import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/features/catalog/domain/entities/discovery.dart';
import 'package:tavada_eats/features/catalog/presentation/widgets/discovery_widgets.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

import '../../helpers/helpers.dart';

const _breakfast = Category(
  id: 'breakfast',
  name: 'Breakfast',
  imageUrl: 'assets/images/categories/breakfast.png',
);

void main() {
  testWidgets('tapping a category hops and reports the tap', (tester) async {
    var taps = 0;
    await tester.pumpApp(
      Center(
        child: CategoryItem(category: _breakfast, onTap: () => taps++),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Breakfast'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion: the icon stays still', (tester) async {
    await tester.pumpApp(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Center(child: CategoryItem(category: _breakfast)),
      ),
    );
    await tester.pump();
    // Nothing keeps animating, so the tree settles immediately.
    await tester.pumpAndSettle();
    expect(find.text('Breakfast'), findsOneWidget);
  });

  testWidgets('loading shows shimmer spheres, then cross-fades to the icon', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await tester.pumpApp(
      Center(
        child: ValueListenableBuilder<bool>(
          valueListenable: loading,
          builder: (context, value, _) => AppSkeleton(
            enabled: value,
            child: const CategoryItem(category: _breakfast),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    // While loading there is no label and no tappable button yet.
    expect(find.text('Breakfast'), findsNothing);
    expect(tester.takeException(), isNull);

    loading.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Breakfast'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('every category has its own tint', () {
    const ids = [
      'breakfast',
      'brunch',
      'lunch',
      'dinner',
      'snacks',
      'drinks',
      'rice_grains',
      'seafood',
      'soup_stews',
      'pastries',
      'vegetarian',
      'grilled_bbq',
    ];
    expect(ids.map(CategoryItem.tintFor).toSet(), hasLength(ids.length));
  });
}
