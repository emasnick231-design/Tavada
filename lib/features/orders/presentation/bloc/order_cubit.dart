import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/orders/domain/entities/order.dart';
import 'package:tavada_eats/features/orders/domain/repositories/orders_repository.dart';

part 'order_cubit.freezed.dart';

@freezed
abstract class OrderState with _$OrderState {
  const factory OrderState({
    @Default(ViewStatus.initial) ViewStatus status,
    Order? order,
    Failure? failure,
    @Default(false) bool isRating,
  }) = _OrderState;
}

/// One order, refreshed every few seconds while it is on its way.
class OrderCubit extends Cubit<OrderState> {
  OrderCubit(
    this._repository,
    this.orderId, {
    this.pollInterval = const Duration(seconds: 2),
  }) : super(const OrderState());

  final OrdersRepository _repository;
  final String orderId;
  final Duration pollInterval;
  Timer? _poll;

  /// The rating the server last confirmed (rollback target).
  int? _savedRating;

  /// The rating save in flight: saves run one at a time, in tap order.
  Future<void>? _saving;
  int _ratingTap = 0;

  /// Loads the order, then keeps it fresh while it is on its way. A failed
  /// first load stops there: the error view's retry calls this again.
  Future<void> load() async {
    if (state.order == null) {
      emit(state.copyWith(status: ViewStatus.loading, failure: null));
    }
    await _fetch();
  }

  Future<void> _fetch() async {
    final result = await _repository.getOrder(orderId);
    if (isClosed) return;
    result.fold(
      (f) {
        // Keep showing the last known order if a background refresh fails.
        if (state.order == null) {
          emit(state.copyWith(status: ViewStatus.failure, failure: f));
        }
      },
      (order) {
        if (!state.isRating) _savedRating = order.rating;
        emit(
          state.copyWith(
            status: ViewStatus.success,
            order: state.isRating
                ? order.copyWith(rating: state.order?.rating)
                : order,
            failure: null,
          ),
        );
      },
    );
    _schedule();
  }

  void _schedule() {
    _poll?.cancel();
    // Only a live order on screen is polled; a missing or forbidden order
    // (404/401) would never load anyway.
    if (state.order?.isActive ?? false) {
      _poll = Timer(pollInterval, () => unawaited(_fetch()));
    }
  }

  /// Shows the stars immediately (optimistic) and rolls back if the server
  /// refuses. Returns the failure, or `null` when the rating was saved (or
  /// a newer tap replaced it: [OrderState.isRating] is then still true).
  Future<Failure?> rate(int rating) async {
    final current = state.order;
    if (current == null) return null;
    final tap = ++_ratingTap;
    emit(
      state.copyWith(isRating: true, order: current.copyWith(rating: rating)),
    );
    // Saves go out one at a time so an older value can never land last;
    // taps made meanwhile collapse into the latest one.
    while (_saving != null) {
      await _saving;
      if (isClosed || tap != _ratingTap) return null;
    }
    final done = Completer<void>();
    _saving = done.future;
    final result = await _repository.rateOrder(orderId, rating);
    _saving = null;
    done.complete();
    if (isClosed) return null;
    final latest = tap == _ratingTap;
    return result.fold(
      (failure) {
        if (latest) {
          emit(
            state.copyWith(
              isRating: false,
              order: state.order?.copyWith(rating: _savedRating),
            ),
          );
        }
        return failure;
      },
      (order) {
        _savedRating = order.rating;
        if (latest) emit(state.copyWith(isRating: false, order: order));
        return null;
      },
    );
  }

  @override
  Future<void> close() {
    _poll?.cancel();
    return super.close();
  }
}
