import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/catalog/catalog.dart';
import 'package:tavada_eats/features/home/presentation/bloc/home_cubit.dart';

class _MockCatalogRepository extends Mock implements CatalogRepository {}

HomeFeed _feed(String sectionId) => HomeFeed(
  sections: [HomeSection(id: sectionId, title: sectionId)],
);

void main() {
  late _MockCatalogRepository repository;

  setUp(() {
    repository = _MockCatalogRepository();
    when(
      repository.getFilters,
    ).thenAnswer((_) async => const Right(CatalogFilters()));
    when(
      () => repository.getHomeFeed(forceRefresh: any(named: 'forceRefresh')),
    ).thenAnswer((_) async => Right(_feed('near_you')));
  });

  test(
    'pull to refresh skips the cache and keeps the feed on screen',
    () async {
      final cubit = HomeCubit(repository);
      await cubit.load();
      final seen = <ViewStatus>[];
      final sub = cubit.stream.listen((s) => seen.add(s.status));

      when(
        () => repository.getHomeFeed(forceRefresh: any(named: 'forceRefresh')),
      ).thenAnswer((_) async => Right(_feed('fresh')));
      await cubit.refresh();
      await pumpEventQueue();

      verify(() => repository.getHomeFeed(forceRefresh: true)).called(1);
      // Never back to the loading skeleton while the pull indicator spins.
      expect(seen, isNot(contains(ViewStatus.loading)));
      expect(cubit.state.feed.sections.single.id, 'fresh');
      await sub.cancel();
      await cubit.close();
    },
  );

  test('a first load still shows the skeleton', () async {
    final cubit = HomeCubit(repository);
    final load = cubit.refresh();
    expect(cubit.state.status, ViewStatus.loading);
    await load;
    expect(cubit.state.status, ViewStatus.success);
    await cubit.close();
  });

  test('a slow older feed never replaces a newer one', () async {
    final slow = Completer<Either<Failure, HomeFeed>>();
    when(
      () => repository.getHomeFeed(),
    ).thenAnswer((_) => slow.future);
    final cubit = HomeCubit(repository);
    final first = cubit.load();
    // New address meanwhile, answered first.
    when(
      () => repository.getHomeFeed(),
    ).thenAnswer((_) async => Right(_feed('new_address')));
    await cubit.load();
    slow.complete(Right(_feed('old_address')));
    await first;
    expect(cubit.state.feed.sections.single.id, 'new_address');
    await cubit.close();
  });
}
