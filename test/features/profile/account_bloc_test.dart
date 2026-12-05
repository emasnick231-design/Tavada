import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/models/money.dart';
import 'package:tavada_eats/features/profile/domain/entities/account_overview.dart';
import 'package:tavada_eats/features/profile/domain/repositories/wallet_repository.dart';
import 'package:tavada_eats/features/profile/presentation/bloc/account_bloc.dart';

class _MockWalletRepository extends Mock implements WalletRepository {}

AccountOverview _overview(int pounds) => AccountOverview(
  walletBalance: Money(pounds * 100),
  rewards: const RewardsSummary(
    points: 0,
    nextRewardPoints: 200,
    rewardValue: Money(500),
  ),
);

/// The wallet singleton outlives sign-out: a load that was in flight for
/// the previous customer must never land after the reset (review-1 #3).
void main() {
  late _MockWalletRepository repository;
  late AccountBloc bloc;

  setUp(() {
    repository = _MockWalletRepository();
    bloc = AccountBloc(repository);
  });

  tearDown(() => bloc.close());

  test('a load in flight when the user changes is dropped', () async {
    final abraham = Completer<Result<AccountOverview>>();
    when(repository.getOverview).thenAnswer((_) => abraham.future);
    bloc.add(const AccountStarted());
    await Future<void>.delayed(Duration.zero);

    bloc.add(const AccountReset());
    await Future<void>.delayed(Duration.zero);
    abraham.complete(Right(_overview(1250)));
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state.overview, isNull);
  });

  test('a refresh in flight when the user changes is dropped', () async {
    when(repository.getOverview).thenAnswer((_) async => Right(_overview(5)));
    bloc.add(const AccountStarted());
    await bloc.stream.firstWhere((s) => s.overview != null);

    final stale = Completer<Result<AccountOverview>>();
    when(repository.getOverview).thenAnswer((_) => stale.future);
    bloc.add(const AccountRefreshed());
    await Future<void>.delayed(Duration.zero);
    bloc.add(const AccountReset());
    await Future<void>.delayed(Duration.zero);
    stale.complete(Right(_overview(1250)));
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state.overview, isNull);
    expect(bloc.state.isRefreshing, isFalse);
  });

  test('the latest refresh wins (wallet changed after an order)', () async {
    final first = Completer<Result<AccountOverview>>();
    final second = Completer<Result<AccountOverview>>();
    final answers = [first, second];
    when(repository.getOverview).thenAnswer((_) => answers.removeAt(0).future);

    bloc.add(const AccountRefreshed());
    await Future<void>.delayed(Duration.zero);
    bloc.add(const AccountRefreshed());
    await Future<void>.delayed(Duration.zero);
    second.complete(Right(_overview(20)));
    await Future<void>.delayed(Duration.zero);
    first.complete(Right(_overview(50)));
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state.overview?.walletBalance, const Money(2000));
  });
}
