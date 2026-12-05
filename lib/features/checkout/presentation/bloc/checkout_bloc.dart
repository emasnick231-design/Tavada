import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tavada_eats/core/bloc/event_transformers.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/models/models.dart';
import 'package:tavada_eats/features/catalog/catalog.dart';
import 'package:tavada_eats/features/checkout/domain/entities/checkout_quote.dart';
import 'package:tavada_eats/features/checkout/domain/repositories/checkout_repository.dart';
import 'package:tavada_eats/features/orders/domain/entities/order.dart';
import 'package:tavada_eats/features/orders/domain/entities/place_order_request.dart';
import 'package:tavada_eats/features/orders/domain/repositories/orders_repository.dart';

part 'checkout_bloc.freezed.dart';
part 'checkout_event.dart';
part 'checkout_state.dart';

/// Drives the checkout screen for one store basket: pricing (quote),
/// delivery/payment preferences, gift details and placing the order.
///
/// Basket contents come from the app-wide `CartBloc` via [CheckoutLinesChanged]
/// so this bloc stays independent of cart persistence.
class CheckoutBloc extends Bloc<CheckoutEvent, CheckoutState> {
  CheckoutBloc({
    required String restaurantId,
    required CheckoutRepository checkoutRepository,
    required OrdersRepository ordersRepository,
    required CatalogRepository catalogRepository,
    this._onOrderPlaced,
  }) : _checkout = checkoutRepository,
       _orders = ordersRepository,
       _catalog = catalogRepository,
       super(CheckoutState(restaurantId: restaurantId)) {
    on<CheckoutStarted>(_onStarted, transformer: restartable());
    on<CheckoutLinesChanged>(_onLinesChanged);
    on<CheckoutModeChanged>(_onModeChanged);
    on<CheckoutPaymentMethodChanged>(
      (e, emit) => emit(state.copyWith(paymentMethod: e.method)),
    );
    on<CheckoutInstructionsChanged>(
      (e, emit) => emit(state.copyWith(instructions: e.instructions)),
    );
    on<CheckoutGiftChanged>((e, emit) => emit(state.copyWith(gift: e.gift)));
    on<CheckoutCutleryToggled>(
      (e, emit) => emit(state.copyWith(cutlery: e.requested)),
    );
    on<_CheckoutQuoteRequested>(_onQuote, transformer: debounceRestartable());
    on<CheckoutQuoteRetried>(
      (e, emit) {
        _quoteInputs++;
        emit(state.copyWith(isQuoting: true, quoteFailure: null));
        add(const _CheckoutQuoteRequested());
      },
    );
    on<CheckoutSubmitted>(_onSubmitted, transformer: droppable());
    on<CheckoutAccountChanged>(_onAccountChanged, transformer: droppable());
  }

  final CheckoutRepository _checkout;
  final OrdersRepository _orders;
  final CatalogRepository _catalog;

  /// Runs once the server accepted the order — even when the page (and this
  /// bloc) was closed meanwhile — so the basket is cleared exactly when the
  /// order exists.
  final void Function(Order order)? _onOrderPlaced;

  /// Bumped whenever the lines, mode or address change, so a slow quote
  /// started earlier can't overwrite a newer one.
  int _quoteInputs = 0;

  Future<void> _onStarted(
    CheckoutStarted event,
    Emitter<CheckoutState> emit,
  ) async {
    emit(
      state.copyWith(
        lines: event.lines,
        status: ViewStatus.loading,
        failure: null,
      ),
    );
    if (event.lines.isEmpty) {
      emit(state.copyWith(status: ViewStatus.success));
      return;
    }
    final inputs = ++_quoteInputs;
    final results = await (
      _catalog.getRestaurant(state.restaurantId),
      _checkout.getPaymentOptions(),
      _quote(event.lines, state.mode),
    ).wait;
    // The basket or mode changed while loading: a newer quote is (or will
    // be) on screen, so this one is dropped.
    final superseded = inputs != _quoteInputs;
    // Payment options are user-scoped: guests have none until they sign in.
    // A quote the server refuses (e.g. address outside the delivery area)
    // is shown on the page, where pickup / another address can fix it.
    final quoteFailure = superseded
        ? state.quoteFailure
        : results.$3.fold<Failure?>(
            (f) => f is ValidationFailure ? f : null,
            (_) => null,
          );
    final failure =
        [
              results.$1,
              if (!superseded && quoteFailure == null) results.$3,
            ]
            .map((r) => r.fold<Failure?>((f) => f, (_) => null))
            .whereType<Failure>()
            .firstOrNull;
    if (failure != null) {
      emit(state.copyWith(status: ViewStatus.failure, failure: failure));
      return;
    }
    emit(
      state.copyWith(
        status: ViewStatus.success,
        restaurant: results.$1.toNullable(),
        paymentOptions: results.$2.toNullable(),
        quote: superseded ? state.quote : results.$3.toNullable(),
        quoteFailure: quoteFailure,
      ),
    );
  }

  void _onLinesChanged(
    CheckoutLinesChanged event,
    Emitter<CheckoutState> emit,
  ) {
    _quoteInputs++;
    emit(state.copyWith(lines: event.lines, isQuoting: event.lines.isNotEmpty));
    if (event.lines.isNotEmpty) add(const _CheckoutQuoteRequested());
  }

  void _onModeChanged(CheckoutModeChanged event, Emitter<CheckoutState> emit) {
    if (event.mode == state.mode) return;
    _quoteInputs++;
    emit(state.copyWith(mode: event.mode, isQuoting: true));
    add(const _CheckoutQuoteRequested());
  }

  Future<void> _onQuote(
    _CheckoutQuoteRequested event,
    Emitter<CheckoutState> emit,
  ) async {
    if (state.isEmpty) return;
    final inputs = _quoteInputs;
    final result = await _quote(state.lines, state.mode);
    if (inputs != _quoteInputs) return;
    result.fold(
      // Keep the old quote visible but block payment until a fresh one.
      (failure) =>
          emit(state.copyWith(isQuoting: false, quoteFailure: failure)),
      (quote) => emit(
        state.copyWith(isQuoting: false, quote: quote, quoteFailure: null),
      ),
    );
  }

  FutureResult<CheckoutQuote> _quote(
    List<OrderLine> lines,
    DeliveryMode mode,
  ) => _checkout.getQuote(
    restaurantId: state.restaurantId,
    items: lines,
    mode: mode,
  );

  /// The user signed in (e.g. from "Make payment" as a guest): load their
  /// wallet and re-price (first-order discounts are per account). When
  /// [CheckoutAccountChanged.submit] is set, pay only if the new total is the
  /// one the customer agreed to; otherwise show it and let them confirm.
  Future<void> _onAccountChanged(
    CheckoutAccountChanged event,
    Emitter<CheckoutState> emit,
  ) async {
    final options = await _checkout.getPaymentOptions();
    emit(
      state.copyWith(
        paymentOptions: options.toNullable() ?? state.paymentOptions,
      ),
    );
    if (state.isEmpty) return;
    final inputs = ++_quoteInputs;
    emit(state.copyWith(isQuoting: true));
    final result = await _quote(state.lines, state.mode);
    if (inputs != _quoteInputs) return;
    final quote = result.toNullable();
    emit(
      quote == null
          // Never pay against a stale quote: block until a retry succeeds.
          ? state.copyWith(
              isQuoting: false,
              quoteFailure: result.fold((f) => f, (_) => null),
            )
          : state.copyWith(isQuoting: false, quote: quote, quoteFailure: null),
    );
    if (!event.submit || quote == null) return;
    final agreed = event.agreedTotal;
    if (agreed != null && agreed != quote.total) {
      emit(state.copyWith(repricedFrom: agreed));
      return;
    }
    await _onSubmitted(CheckoutSubmitted(address: event.address), emit);
  }

  Future<void> _onSubmitted(
    CheckoutSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    if (!state.canSubmit) return;
    emit(
      state.copyWith(
        submitStatus: SubmitStatus.submitting,
        submitFailure: null,
        repricedFrom: null,
      ),
    );
    final result = await _orders.placeOrder(
      PlaceOrderRequest(
        restaurantId: state.restaurantId,
        items: state.lines,
        deliveryMode: state.mode,
        paymentMethod: state.paymentMethod,
        address: state.mode == DeliveryMode.delivery ? event.address : null,
        instructions: state.instructions,
        gift: state.gift,
        cutlery: state.cutlery,
      ),
    );
    result.fold(
      (failure) => emit(
        state.copyWith(
          submitStatus: SubmitStatus.failure,
          submitFailure: failure,
        ),
      ),
      (order) {
        _onOrderPlaced?.call(order);
        emit(
          state.copyWith(
            submitStatus: SubmitStatus.success,
            placedOrder: order,
          ),
        );
      },
    );
  }
}
