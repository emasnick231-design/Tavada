import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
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
import 'package:tavada_eats/features/catalog/presentation/widgets/restaurant_card.dart';
import 'package:tavada_eats/features/restaurant/presentation/pages/restaurant_page.dart';

import '../../helpers/helpers.dart';

class _MockCatalog extends Mock implements CatalogRepository {}

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

void main() {
  final restaurant = RestaurantCard.placeholderRestaurant().copyWith(
    id: 'mide-lagos',
    name: 'Mide Lagos',
  );
  late MethodCall? shared;
  late String? copied;

  setUp(() {
    buildTestHydratedStorage();
    final catalog = _MockCatalog();
    when(
      () => catalog.getRestaurant(any()),
    ).thenAnswer((_) async => Right<Failure, Restaurant>(restaurant));
    when(
      () => catalog.getMenu(any()),
    ).thenAnswer((_) async => const Right<Failure, List<MenuSection>>([]));
    when(
      () => catalog.getPopularItems(restaurantId: any(named: 'restaurantId')),
    ).thenAnswer((_) async => const Right<Failure, List<MenuItem>>([]));
    sl.registerSingleton<CatalogRepository>(catalog);

    shared = null;
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(_shareChannel, null);
    await sl.reset();
  });

  Future<void> pumpPage(WidgetTester tester) async {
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
          home: RestaurantPage(restaurantId: 'mide-lagos', preview: restaurant),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
  }

  testWidgets('Share sends the https link to the share sheet', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          shared = call;
          return 'com.whatsapp';
        });
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Share'));
    await tester.pump();

    expect(shared?.method, 'share');
    final text =
        (shared!.arguments as Map<Object?, Object?>)['text']! as String;
    expect(text, contains('Order from Mide Lagos on Tavada Eats'));
    expect(text, endsWith('https://tavada.app/restaurant/mide-lagos'));
    expect(copied, isNull);
    // Let the page's remaining animations finish.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('without a share sheet the link is copied instead', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          throw PlatformException(code: 'unavailable');
        });
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(copied, 'https://tavada.app/restaurant/mide-lagos');
    expect(find.text('Link copied'), findsOneWidget);
    // Let the toast time out.
    await tester.pump(const Duration(seconds: 4));
  });
}
