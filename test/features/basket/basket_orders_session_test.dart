import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Right;
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';
import 'package:tavada_eats/features/basket/presentation/pages/basket_page.dart';
import 'package:tavada_eats/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:tavada_eats/features/orders/domain/entities/order.dart';
import 'package:tavada_eats/features/orders/domain/entities/place_order_request.dart';
import 'package:tavada_eats/features/orders/domain/repositories/orders_repository.dart';

import '../../helpers/helpers.dart';

class _MockSecureStorage extends Mock implements SecureStorage {}

class _MockOrders extends Mock implements OrdersRepository {}

void main() {
  const user = UserProfile(
    id: 'u_tunde',
    firstName: 'Tunde',
    lastName: 'Bakare',
    email: 't@x.com',
  );
  late _MockOrders orders;
  late SessionCubit session;

  setUpAll(() => registerFallbackValue(OrderListType.completed));

  setUp(() {
    buildTestHydratedStorage();
    final secure = _MockSecureStorage();
    when(
      () => secure.writeTokens(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    when(secure.clear).thenAnswer((_) async {});
    session = SessionCubit(secure);
    orders = _MockOrders();
    when(
      () => orders.getOrders(any()),
    ).thenAnswer((_) async => const Right<Failure, List<Order>>([]));
    sl.registerSingleton<OrdersRepository>(orders);
  });

  tearDown(() async {
    await sl.reset();
    await session.close();
  });

  // The tab stays alive under the auth pages: signing in from its prompt
  // must load the new account's orders (it used to stay on the prompt's
  // never-loaded state).
  testWidgets('signing in from the orders prompt loads the orders', (
    tester,
  ) async {
    // Illustrations and shimmer keep animating, so never "settle".
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    await tester.pumpApp(
      MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => CartBloc()),
        ],
        child: const BasketPage(),
      ),
    );
    await tester.tap(find.text('Completed'));
    await settle();
    expect(find.text('Sign in to continue'), findsOneWidget);
    verifyNever(() => orders.getOrders(any()));

    await session.signIn(user: user, accessToken: 'tk');
    await settle();

    expect(find.text('Sign in to continue'), findsNothing);
    verify(() => orders.getOrders(OrderListType.completed)).called(1);
  });
}
