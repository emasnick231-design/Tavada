import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:tavada_eats/features/restaurant/presentation/bloc/reviews_cubit.dart';

class _MockCatalog extends Mock implements CatalogRepository {}

Review _review(String id, {bool mine = false}) => Review(
  id: id,
  authorName: 'Customer $id',
  rating: 5,
  comment: 'Lovely',
  createdAt: DateTime(2026),
  isMine: mine,
);

const _summary = ReviewSummary(average: 4.5, total: 3);

void main() {
  late _MockCatalog catalog;

  setUp(() => catalog = _MockCatalog());

  void firstPage(List<Review> reviews, {bool hasMore = true}) =>
      when(
        () => catalog.getReviews('mide'),
      ).thenAnswer(
        (_) async => Right(
          ReviewPage(summary: _summary, reviews: reviews, hasMore: hasMore),
        ),
      );

  test('a failed quiet refresh keeps the reviews on screen', () async {
    firstPage([_review('a')]);
    final cubit = ReviewsCubit(catalog, 'mide');
    await cubit.load();
    when(
      () => catalog.getReviews('mide'),
    ).thenAnswer((_) async => const Left(NetworkFailure()));
    await cubit.refresh();
    expect(cubit.state.status.isSuccess, isTrue);
    expect(cubit.state.reviews.map((r) => r.id), ['a']);
    await cubit.close();
  });

  test('a next page counted from the old first page is dropped after a '
      'refresh', () async {
    firstPage([_review('a'), _review('b')]);
    final cubit = ReviewsCubit(catalog, 'mide');
    await cubit.load();

    final page2 = Completer<Either<Failure, ReviewPage>>();
    when(
      () => catalog.getReviews('mide', page: 2),
    ).thenAnswer((_) => page2.future);
    final more = cubit.loadMore();
    expect(cubit.state.isLoadingMore, isTrue);

    // The customer posted a review: it now leads the first page.
    firstPage([_review('mine', mine: true), _review('a')]);
    await cubit.refresh();
    page2.complete(
      Right(ReviewPage(summary: _summary, reviews: [_review('b')], page: 2)),
    );
    await more;

    expect(cubit.state.reviews.map((r) => r.id), ['mine', 'a']);
    expect(cubit.state.isLoadingMore, isFalse);
    expect(cubit.mine?.id, 'mine');
    await cubit.close();
  });

  test('only the newest first-page load lands', () async {
    final slow = Completer<Either<Failure, ReviewPage>>();
    when(() => catalog.getReviews('mide')).thenAnswer((_) => slow.future);
    final cubit = ReviewsCubit(catalog, 'mide');
    final first = cubit.load();
    // Signed in meanwhile: the refresh carries the customer's own review.
    firstPage([_review('mine', mine: true)]);
    await cubit.refresh();
    slow.complete(
      Right(ReviewPage(summary: _summary, reviews: [_review('a')])),
    );
    await first;
    expect(cubit.state.reviews.map((r) => r.id), ['mine']);
    await cubit.close();
  });
}
