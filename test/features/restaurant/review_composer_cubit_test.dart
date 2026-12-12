import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:tavada_eats/features/restaurant/presentation/bloc/review_composer_cubit.dart';

class _MockCatalog extends Mock implements CatalogRepository {}

void main() {
  late _MockCatalog catalog;
  final saved = Review(
    id: 'r1',
    authorName: 'Tunde B.',
    rating: 4,
    comment: 'Great',
    createdAt: DateTime(2026),
    isMine: true,
  );

  setUp(() {
    catalog = _MockCatalog();
    when(
      () => catalog.saveReview(
        any(),
        rating: any(named: 'rating'),
        comment: any(named: 'comment'),
      ),
    ).thenAnswer((_) async => Right<Failure, Review>(saved));
    when(
      () => catalog.deleteMyReview(any()),
    ).thenAnswer((_) async => const Right<Failure, Unit>(unit));
  });

  test('needs a star rating before it can be posted', () async {
    final cubit = ReviewComposerCubit(catalog, 'mide-lagos');
    expect(cubit.state.canSubmit, isFalse);
    await cubit.submit();
    verifyNever(
      () => catalog.saveReview(
        any(),
        rating: any(named: 'rating'),
        comment: any(named: 'comment'),
      ),
    );
    cubit.rate(4);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('posts the rating and the trimmed comment', () async {
    final cubit = ReviewComposerCubit(catalog, 'mide-lagos', initialRating: 3)
      ..rate(4)
      ..write('  Great jollof  ');
    await cubit.submit();
    verify(
      () => catalog.saveReview(
        'mide-lagos',
        rating: 4,
        comment: 'Great jollof',
      ),
    ).called(1);
    expect(cubit.state.outcome, ReviewOutcome.posted);
  });

  test('editing starts from the existing review and can delete it', () async {
    final cubit = ReviewComposerCubit(catalog, 'mide-lagos', existing: saved);
    expect(cubit.isEditing, isTrue);
    expect(cubit.state.rating, 4);
    expect(cubit.state.comment, 'Great');
    await cubit.submit();
    expect(cubit.state.outcome, ReviewOutcome.updated);

    final again = ReviewComposerCubit(catalog, 'mide-lagos', existing: saved);
    await again.delete();
    verify(() => catalog.deleteMyReview('mide-lagos')).called(1);
    expect(again.state.outcome, ReviewOutcome.deleted);
  });

  test('a failure is shown and nothing closes', () async {
    when(
      () => catalog.saveReview(
        any(),
        rating: any(named: 'rating'),
        comment: any(named: 'comment'),
      ),
    ).thenAnswer((_) async => const Left(NetworkFailure()));
    final cubit = ReviewComposerCubit(catalog, 'mide-lagos', initialRating: 5);
    await cubit.submit();
    expect(cubit.state.failure, isA<NetworkFailure>());
    expect(cubit.state.outcome, isNull);
    expect(cubit.state.canSubmit, isTrue);
  });
}
