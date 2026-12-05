import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/models/models.dart';
import 'package:tavada_eats/features/catalog/catalog.dart';
import 'package:tavada_eats/features/checkout/domain/entities/checkout_quote.dart';
import 'package:tavada_eats/features/checkout/domain/repositories/checkout_repository.dart';
import 'package:tavada_eats/features/checkout/presentation/bloc/checkout_bloc.dart';
import 'package:tavada_eats/features/orders/domain/entities/order.dart';
import 'package:tavada_eats/features/orders/domain/entities/place_order_request.dart';
import 'package:tavada_eats/features/orders/domain/repositories/orders_repository.dart';

class _MockCheckout extends Mock implements CheckoutRepository {}

class _MockOrders extends Mock implements OrdersRepository {}

class _MockCatalog extends Mock implements CatalogRepository {}

class _FakePlaceOrderRequest extends Fake implements PlaceOrderRequest {}

void main() {
  setUpAll(() {
    registerFallbackValue(DeliveryMode.delivery);
    registerFallbackValue(_FakePlaceOrderRequest());
  });

  const restaurant = Restaurant(
    id: 'r',
    name: 'Mide Lagos',
    logoUrl: '',
    coverUrl: '',
    cuisine: 'Nigerian',
    rating: 4.8,
    ratingCount: 10,
    etaMinutes: 20,
    distanceMiles: 0.5,
    deliveryFee: Money.zero,
    shortAddress: '',
    address: '',
    location: GeoPoint(latitude: 0, longitude: 0),
  );

  CheckoutQuote quote(int totalPence) => CheckoutQuote(
    subtotal: Money(totalPence),
    deliveryFee: Money.zero,
    serviceFee: Money.zero,
    total: Money(totalPence),
  );

  OrderLine line(int quantity) => OrderLine(
    id: 'l1',
    menuItemId: 'jollof',
    name: 'Jollof',
    imageUrl: '',
    quantity: quantity,
    basePrice: const Money(1000),
  );

  final order = Order(
    id: 'o1',
    restaurant: const OrderRestaurant(id: 'r', name: 'Mide Lagos', logoUrl: ''),
    items: const [],
    status: OrderStatus.placed,
    placedAt: DateTime(2026),
    estimatedArrival: DateTime(2026),
    subtotal: Money.zero,
    deliveryFee: Money.zero,
    serviceFee: Money.zero,
    total: Money.zero,
  );

  late _MockCheckout checkout;
  late _MockOrders orders;
  late _MockCatalog catalog;

  setUp(() {
    checkout = _MockCheckout();
    orders = _MockOrders();
    catalog = _MockCatalog();
    when(
      () => catalog.getRestaurant('r'),
    ).thenAnswer((_) async => const Right(restaurant));
    when(checkout.getPaymentOptions).thenAnswer(
      (_) async => const Right(PaymentOptions(walletBalance: Money(100000))),
    );
    when(
      () => orders.placeOrder(any()),
    ).thenAnswer((_) async => Right(order));
  });

  void quoteReturns(FutureOr<Result<CheckoutQuote>> Function() answer) => when(
    () => checkout.getQuote(
      restaurantId: any(named: 'restaurantId'),
      items: any(named: 'items'),
      mode: any(named: 'mode'),
    ),
  ).thenAnswer((_) async => answer());

  CheckoutBloc build({void Function(Order)? onOrderPlaced}) => CheckoutBloc(
    restaurantId: 'r',
    checkoutRepository: checkout,
    ordersRepository: orders,
    catalogRepository: catalog,
    onOrderPlaced: onOrderPlaced,
  );

  Future<CheckoutBloc> started({void Function(Order)? onOrderPlaced}) async {
    final bloc = build(onOrderPlaced: onOrderPlaced)
      ..add(CheckoutStarted([line(1)]));
    await bloc.stream.firstWhere((s) => s.status.isSuccess);
    return bloc;
  }

  group('signing in at checkout', () {
    test('a changed total is shown and nothing is charged', () async {
      quoteReturns(() => Right(quote(1700)));
      final bloc = await started();
      // Signed in: the first-order discount no longer applies.
      quoteReturns(() => Right(quote(2000)));
      bloc.add(
        const CheckoutAccountChanged(submit: true, agreedTotal: Money(1700)),
      );
      final state = await bloc.stream.firstWhere(
        (s) => s.repricedFrom != null,
      );
      expect(state.quote?.total, const Money(2000));
      expect(state.repricedFrom, const Money(1700));
      expect(state.submitStatus, SubmitStatus.idle);
      verifyNever(() => orders.placeOrder(any()));
      await bloc.close();
    });

    test('the same total pays straight away', () async {
      quoteReturns(() => Right(quote(1700)));
      final placed = <Order>[];
      final bloc = await started(onOrderPlaced: placed.add);
      bloc.add(
        const CheckoutAccountChanged(submit: true, agreedTotal: Money(1700)),
      );
      await bloc.stream.firstWhere((s) => s.submitStatus.isSuccess);
      verify(() => orders.placeOrder(any())).called(1);
      expect(placed, [order]);
      await bloc.close();
    });

    test(
      'a failed re-quote blocks payment instead of using the old one',
      () async {
        quoteReturns(() => Right(quote(1700)));
        final bloc = await started();
        quoteReturns(() => const Left(NetworkFailure()));
        bloc.add(
          const CheckoutAccountChanged(submit: true, agreedTotal: Money(1700)),
        );
        final state = await bloc.stream.firstWhere(
          (s) => s.quoteFailure != null && !s.isQuoting,
        );
        expect(state.canSubmit, isFalse);
        verifyNever(() => orders.placeOrder(any()));
        await bloc.close();
      },
    );
  });

  test('a slow first quote does not overwrite a newer one', () async {
    final first = Completer<Result<CheckoutQuote>>();
    var calls = 0;
    quoteReturns(() {
      calls++;
      return calls == 1 ? first.future : Right(quote(3000));
    });
    // The customer bumps the quantity while checkout is still loading.
    final bloc = build()
      ..add(CheckoutStarted([line(1)]))
      ..add(CheckoutLinesChanged([line(3)]));
    await bloc.stream.firstWhere((s) => s.quote?.total == const Money(3000));
    first.complete(Right(quote(1000)));
    final state = await bloc.stream.firstWhere((s) => s.status.isSuccess);
    expect(state.quote?.total, const Money(3000));
    expect(state.lines.single.quantity, 3);
    await bloc.close();
  });

  test('the basket is cleared even if checkout closed mid-payment', () async {
    quoteReturns(() => Right(quote(1700)));
    final response = Completer<Result<Order>>();
    when(
      () => orders.placeOrder(any()),
    ).thenAnswer((_) => response.future);
    final placed = <Order>[];
    final bloc = await started(onOrderPlaced: placed.add)
      ..add(const CheckoutSubmitted(address: null));
    await bloc.stream.firstWhere((s) => s.submitStatus.isSubmitting);
    // The customer leaves the page while the payment is in flight.
    await bloc.close();
    response.complete(Right(order));
    await pumpEventQueue();
    expect(placed, [order]);
  });
}
