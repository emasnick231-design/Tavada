import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tavada_eats/core/bloc/event_transformers.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/profile/domain/entities/account_overview.dart';
import 'package:tavada_eats/features/profile/domain/repositories/wallet_repository.dart';

part 'account_bloc.freezed.dart';

sealed class AccountEvent {
  const AccountEvent();
}

/// Loads the overview; refreshes silently when data is already on screen.
final class AccountStarted extends AccountEvent {
  const AccountStarted();
}

/// Pull-to-refresh / screen re-entry, or the wallet changed elsewhere
/// (order paid from the wallet, refund, points earned):
/// `sl<AccountBloc>().add(const AccountRefreshed())`. The latest request
/// wins, so a refresh asked for after a change always reflects it.
final class AccountRefreshed extends AccountEvent {
  const AccountRefreshed();
}

/// Another screen mutated the account (top-up, redeem) and has fresh data.
final class AccountOverviewChanged extends AccountEvent {
  const AccountOverviewChanged(this.overview);

  final AccountOverview overview;
}

/// The signed-in user changed (sign out, another account): forget the
/// previous customer's wallet and rewards.
final class AccountReset extends AccountEvent {
  const AccountReset();
}

@freezed
abstract class AccountState with _$AccountState {
  const factory AccountState({
    @Default(ViewStatus.initial) ViewStatus status,
    AccountOverview? overview,
    Failure? failure,
    @Default(false) bool isRefreshing,
  }) = _AccountState;
}

/// Wallet balance + rewards for the profile tab.
///
/// Registered as an app-lifetime singleton so every screen that changes the
/// wallet (add money, rewards) keeps the profile in sync.
class AccountBloc extends Bloc<AccountEvent, AccountState> {
  AccountBloc(this._repository) : super(const AccountState()) {
    on<AccountStarted>(_onStarted, transformer: droppable());
    on<AccountRefreshed>(
      (_, emit) => _refresh(emit),
      transformer: restartable(),
    );
    on<AccountReset>((_, emit) {
      // Loads still in flight belong to the previous customer.
      _generation++;
      emit(const AccountState());
    });
    on<AccountOverviewChanged>((event, emit) {
      // Fresher than anything a load started earlier would bring back.
      _generation++;
      emit(
        state.copyWith(
          status: ViewStatus.success,
          overview: event.overview,
          failure: null,
          isRefreshing: false,
        ),
      );
    });
  }

  final WalletRepository _repository;

  /// Bumped whenever earlier loads must not land (user changed, newer data).
  int _generation = 0;

  Future<void> _onStarted(
    AccountStarted event,
    Emitter<AccountState> emit,
  ) async {
    if (state.overview != null) return _refresh(emit);
    final generation = _generation;
    emit(state.copyWith(status: ViewStatus.loading, failure: null));
    final result = await _repository.getOverview();
    if (generation != _generation) return;
    result.fold(
      (failure) => emit(
        state.copyWith(status: ViewStatus.failure, failure: failure),
      ),
      (overview) => emit(
        state.copyWith(status: ViewStatus.success, overview: overview),
      ),
    );
  }

  Future<void> _refresh(Emitter<AccountState> emit) async {
    final generation = _generation;
    emit(state.copyWith(isRefreshing: true));
    final result = await _repository.getOverview();
    if (generation != _generation) return;
    result.fold(
      (failure) => emit(
        state.copyWith(
          isRefreshing: false,
          failure: failure,
          status: state.overview == null ? ViewStatus.failure : state.status,
        ),
      ),
      (overview) => emit(
        state.copyWith(
          isRefreshing: false,
          overview: overview,
          status: ViewStatus.success,
          failure: null,
        ),
      ),
    );
  }
}
