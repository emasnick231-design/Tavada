import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/models/money.dart';
import 'package:tavada_eats/features/orders/domain/entities/order.dart';
import 'package:tavada_eats/features/orders/domain/repositories/orders_repository.dart';
import 'package:tavada_eats/features/orders/presentation/bloc/order_cubit.dart';

class _MockOrdersRepository extends Mock implements OrdersRepository {}

void main() {
  final order = Order(
    id: '1',
    restaurant: const OrderRestaurant(id: 'r', name: 'Mide Lagos', logoUrl: ''),
    items: const [],
    status: OrderStatus.delivered,
    placedAt: DateTime(2026),
    estimatedArrival: DateTime(2026),
    subtotal: Money.zero,
    deliveryFee: Money.zero,
    serviceFee: Money.zero,
    total: Money.zero,
  );

  // UX review #21: stars fill on tap and roll back when saving fails.
  test('rating is optimistic and rolls back on failure', () async {
    final repository = _MockOrdersRepository();
    when(() => repository.getOrder('1')).thenAnswer((_) async => Right(order));
    when(
      () => repository.rateOrder('1', 4),
    ).thenAnswer((_) async => const Left(NetworkFailure()));
    final cubit = OrderCubit(repository, '1');
    await cubit.load();
    final future = cubit.rate(4);
    expect(cubit.state.order?.rating, 4);
    expect(await future, isA<NetworkFailure>());
    expect(cubit.state.order?.rating, isNull);
    await cubit.close();
  });

  // Review 3 #3: a missing order used to be re-requested forever, with the
  // error view and the loader swapping every poll.
  test('a failed first load does not poll', () async {
    final repository = _MockOrdersRepository();
    when(
      () => repository.getOrder('1'),
    ).thenAnswer((_) async => const Left(NotFoundFailure()));
    final cubit = OrderCubit(
      repository,
      '1',
      pollInterval: const Duration(milliseconds: 10),
    );
    final statuses = <ViewStatus>[];
    final sub = cubit.stream.listen((s) => statuses.add(s.status));
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    verify(() => repository.getOrder('1')).called(1);
    expect(statuses, [ViewStatus.loading, ViewStatus.failure]);
    await sub.cancel();
    await cubit.close();
  });

  test('a live order is refreshed without flashing the loader', () async {
    final repository = _MockOrdersRepository();
    final live = order.copyWith(status: OrderStatus.preparing);
    var calls = 0;
    when(() => repository.getOrder('1')).thenAnswer((_) async {
      calls++;
      return calls == 2 ? const Left(NetworkFailure()) : Right(live);
    });
    final cubit = OrderCubit(
      repository,
      '1',
      pollInterval: const Duration(milliseconds: 10),
    );
    final statuses = <ViewStatus>[];
    final sub = cubit.stream.listen((s) => statuses.add(s.status));
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(calls, greaterThan(2));
    expect(statuses.where((s) => s != ViewStatus.success), [
      ViewStatus.loading,
    ]);
    await sub.cancel();
    await cubit.close();
  });

  // Review 3 #8: taps 3 then 5 used to race; the older value could land last.
  test('fast re-rating saves in order and keeps the last choice', () async {
    final repository = _MockOrdersRepository();
    when(() => repository.getOrder('1')).thenAnswer((_) async => Right(order));
    final first = Completer<Either<Failure, Order>>();
    final saved = <int>[];
    when(() => repository.rateOrder('1', any())).thenAnswer((inv) {
      final rating = inv.positionalArguments[1] as int;
      saved.add(rating);
      return rating == 3
          ? first.future
          : Future.value(Right(order.copyWith(rating: rating)));
    });
    final cubit = OrderCubit(repository, '1');
    await cubit.load();
    final three = cubit.rate(3);
    final four = cubit.rate(4);
    final five = cubit.rate(5);
    expect(cubit.state.order?.rating, 5);
    // Nothing else goes out while the first save is in flight.
    expect(saved, [3]);
    first.complete(Right(order.copyWith(rating: 3)));
    expect(await three, isNull);
    expect(await four, isNull);
    expect(await five, isNull);
    expect(saved, [3, 5]);
    expect(cubit.state.order?.rating, 5);
    expect(cubit.state.isRating, isFalse);
    await cubit.close();
  });
}
