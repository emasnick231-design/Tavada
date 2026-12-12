import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:tavada_eats/features/catalog/domain/entities/menu.dart';
import 'package:tavada_eats/features/catalog/domain/entities/restaurant.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:tavada_eats/features/catalog/presentation/widgets/dish_widgets.dart';
import 'package:tavada_eats/features/catalog/presentation/widgets/restaurant_card.dart';
import 'package:tavada_eats/features/restaurant/presentation/pages/restaurant_page.dart';

import '../../helpers/helpers.dart';

class _MockCatalog extends Mock implements CatalogRepository {}

void main() {
  final restaurant = RestaurantCard.placeholderRestaurant().copyWith(
    id: 'mide',
    name: 'Mide Lagos',
    aiSummary: 'Customers praise the jollof.',
    offers: const [
      RestaurantOffer(
        id: 'a',
        type: OfferType.freeDelivery,
        title: 'Free delivery',
        subtitle: "Don't worry, it's on us",
      ),
    ],
  );
  final popular = [
    DishCard.placeholderItem().copyWith(
      id: 'jollof',
      restaurantId: 'mide',
      name: 'Jollof haven',
    ),
  ];
  late Completer<void> backend;

  setUp(() {
    buildTestHydratedStorage();
    backend = Completer();
    final catalog = _MockCatalog();
    when(() => catalog.getRestaurant(any())).thenAnswer((_) async {
      await backend.future;
      return Right<Failure, Restaurant>(restaurant);
    });
    when(() => catalog.getMenu(any())).thenAnswer((_) async {
      await backend.future;
      return const Right<Failure, List<MenuSection>>([]);
    });
    when(
      () => catalog.getPopularItems(restaurantId: any(named: 'restaurantId')),
    ).thenAnswer((_) async {
      await backend.future;
      return Right<Failure, List<MenuItem>>(popular);
    });
    sl.registerSingleton<CatalogRepository>(catalog);
  });

  tearDown(sl.reset);

  bool skeletonOver(WidgetTester tester, Finder finder) =>
      Skeletonizer.maybeOf(tester.element(finder))?.enabled ?? false;

  testWidgets('opened from a card: what the card knew stays crisp while only '
      'the rest shimmers, then the dishes slot in', (tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => CartBloc()),
          BlocProvider(
            create: (_) =>
                SessionCubit(SecureStorage(const FlutterSecureStorage())),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          supportedLocales: supportedAppLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: SkeletonizerConfig(
            data: AppTheme.skeleton,
            child: RestaurantPage(restaurantId: 'mide', preview: restaurant),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Known details are real content, not bones.
    for (final text in ['Mide Lagos', 'Free delivery']) {
      expect(skeletonOver(tester, find.text(text).first), isFalse);
    }
    // Popular orders: real title, shimmering placeholder dishes.
    final title = find.text('Popular orders');
    expect(skeletonOver(tester, title), isFalse);
    expect(find.text('Dish name here'), findsWidgets);
    expect(skeletonOver(tester, find.text('Dish name here').first), isTrue);

    // The backend answers (on the real clock, like a network reply).
    await tester.runAsync(() async {
      backend.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Dish name here'), findsNothing);
    expect(find.text('Jollof haven'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
