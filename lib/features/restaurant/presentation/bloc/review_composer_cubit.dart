import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';

/// What happened to the customer's review when the composer closed.
enum ReviewOutcome { posted, updated, deleted }

@immutable
class ReviewComposerState {
  const ReviewComposerState({
    this.rating = 0,
    this.comment = '',
    this.status = SubmitStatus.idle,
    this.failure,
    this.outcome,
  });

  final int rating;
  final String comment;
  final SubmitStatus status;
  final Failure? failure;

  /// Set once the review was saved or deleted.
  final ReviewOutcome? outcome;

  bool get canSubmit => rating > 0 && !status.isSubmitting;

  ReviewComposerState copyWith({
    int? rating,
    String? comment,
    SubmitStatus? status,
    Failure? failure,
    ReviewOutcome? outcome,
  }) => ReviewComposerState(
    rating: rating ?? this.rating,
    comment: comment ?? this.comment,
    status: status ?? this.status,
    failure: failure,
    outcome: outcome ?? this.outcome,
  );
}

/// Writes, edits or deletes the signed-in customer's review of one store.
class ReviewComposerCubit extends Cubit<ReviewComposerState> {
  ReviewComposerCubit(
    this._repository,
    this.restaurantId, {
    Review? existing,
    int initialRating = 0,
  }) : isEditing = existing != null,
       super(
         ReviewComposerState(
           rating: existing?.rating ?? initialRating,
           comment: existing?.comment ?? '',
         ),
       );

  final CatalogRepository _repository;
  final String restaurantId;

  /// Editing a review the customer already wrote (vs writing a new one).
  final bool isEditing;

  static const maxCommentLength = 500;

  void rate(int stars) => emit(state.copyWith(rating: stars.clamp(1, 5)));

  void write(String comment) => emit(state.copyWith(comment: comment));

  Future<void> submit() async {
    if (!state.canSubmit) return;
    emit(state.copyWith(status: SubmitStatus.submitting));
    final result = await _repository.saveReview(
      restaurantId,
      rating: state.rating,
      comment: state.comment.trim(),
    );
    if (isClosed) return;
    emit(
      result.fold(
        (f) => state.copyWith(status: SubmitStatus.failure, failure: f),
        (_) => state.copyWith(
          status: SubmitStatus.success,
          outcome: isEditing ? ReviewOutcome.updated : ReviewOutcome.posted,
        ),
      ),
    );
  }

  Future<void> delete() async {
    if (state.status.isSubmitting) return;
    emit(state.copyWith(status: SubmitStatus.submitting));
    final result = await _repository.deleteMyReview(restaurantId);
    if (isClosed) return;
    emit(
      result.fold(
        (f) => state.copyWith(status: SubmitStatus.failure, failure: f),
        (_) => state.copyWith(
          status: SubmitStatus.success,
          outcome: ReviewOutcome.deleted,
        ),
      ),
    );
  }
}
