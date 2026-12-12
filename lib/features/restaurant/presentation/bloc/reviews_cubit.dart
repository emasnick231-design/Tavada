import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';

part 'reviews_cubit.freezed.dart';

@freezed
abstract class ReviewsState with _$ReviewsState {
  const factory ReviewsState({
    @Default(ViewStatus.initial) ViewStatus status,
    ReviewSummary? summary,
    @Default([]) List<Review> reviews,
    @Default(0) int page,
    @Default(false) bool hasMore,
    @Default(false) bool isLoadingMore,
    Failure? failure,
  }) = _ReviewsState;
}

/// Paginated restaurant reviews. The customer's own review, if any, comes
/// first (the API sorts it to the top).
class ReviewsCubit extends Cubit<ReviewsState> {
  ReviewsCubit(this._repository, this.restaurantId)
    : super(const ReviewsState());

  final CatalogRepository _repository;
  final String restaurantId;

  /// The signed-in customer's review among those loaded.
  Review? get mine {
    for (final r in state.reviews) {
      if (r.isMine) return r;
    }
    return null;
  }

  /// Bumped when a first-page load starts and when it lands: answers
  /// started before it (an older load, a next page counted from the old
  /// first page) are dropped.
  int _generation = 0;

  Future<void> load() async {
    emit(const ReviewsState(status: ViewStatus.loading));
    await _fetchFirstPage();
  }

  /// Reloads the first page in place, without the loading skeleton (after
  /// the customer posted, edited or deleted their review, or signed in).
  /// If that fails, the reviews already on screen stay.
  Future<void> refresh() => _fetchFirstPage(quiet: true);

  Future<void> _fetchFirstPage({bool quiet = false}) async {
    final generation = ++_generation;
    final result = await _repository.getReviews(restaurantId);
    if (isClosed || generation != _generation) return;
    // Next pages asked for meanwhile were counted from the old first page.
    _generation++;
    final keepShown = quiet && state.status.isSuccess;
    emit(
      result.fold(
        (f) => keepShown
            ? state.copyWith(isLoadingMore: false)
            : state.copyWith(
                status: ViewStatus.failure,
                failure: f,
                isLoadingMore: false,
              ),
        (page) => state.copyWith(
          status: ViewStatus.success,
          summary: page.summary,
          reviews: page.reviews,
          page: page.page,
          hasMore: page.hasMore,
          isLoadingMore: false,
          failure: null,
        ),
      ),
    );
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore) return;
    final generation = _generation;
    emit(state.copyWith(isLoadingMore: true));
    final result = await _repository.getReviews(
      restaurantId,
      page: state.page + 1,
    );
    if (isClosed || generation != _generation) return;
    emit(
      result.fold(
        (_) => state.copyWith(isLoadingMore: false),
        (page) => state.copyWith(
          isLoadingMore: false,
          reviews: [...state.reviews, ...page.reviews],
          page: page.page,
          hasMore: page.hasMore,
        ),
      ),
    );
  }
}
