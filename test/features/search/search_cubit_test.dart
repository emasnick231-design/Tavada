import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/storage/local_storage.dart';
import 'package:tavada_eats/features/catalog/catalog.dart';
import 'package:tavada_eats/features/search/presentation/bloc/search_cubit.dart';

class _MockCatalogRepository extends Mock implements CatalogRepository {}

void main() {
  late _MockCatalogRepository repository;
  late LocalStorage storage;

  setUpAll(() => registerFallbackValue(const RestaurantFilter()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = LocalStorage(await SharedPreferences.getInstance());
    repository = _MockCatalogRepository();
    when(repository.getCategories).thenAnswer(
      (_) async => const Right([
        Category(id: 'breakfast', name: 'Breakfast', imageUrl: ''),
      ]),
    );
    when(repository.getFilters).thenAnswer(
      (_) async => const Right(
        CatalogFilters(
          cuisines: [
            Cuisine(id: 'nigerian', name: 'Nigerian', imageUrl: ''),
            Cuisine(id: 'south_african', name: 'South African', imageUrl: ''),
          ],
        ),
      ),
    );
    when(
      () => repository.search(any(), filter: any(named: 'filter')),
    ).thenAnswer(
      (i) async =>
          Right(SearchResults(query: '${i.positionalArguments.first}')),
    );
  });

  // Client report U3: typing a cuisine selects its tab.
  test('typing a cuisine name selects that cuisine', () async {
    final cubit = SearchCubit(repository, storage);
    await cubit.loadDiscovery();
    await cubit.submit('nigerian food');
    expect(cubit.state.filter.cuisineIds, {'nigerian'});
    verify(
      () => repository.search(
        'nigerian food',
        filter: const RestaurantFilter(cuisineIds: {'nigerian'}),
      ),
    ).called(1);
    await cubit.close();
  });

  // UX review #22: a free-text search drops a hidden category filter.
  test('free text after a category tile drops the category', () async {
    final cubit = SearchCubit(repository, storage);
    await cubit.loadDiscovery();
    await cubit.submit(
      'Breakfast',
      filter: const RestaurantFilter(categoryId: 'breakfast'),
    );
    expect(cubit.state.filter.categoryId, 'breakfast');
    await cubit.submit('jollof');
    expect(cubit.state.filter.categoryId, isNull);
    expect(cubit.state.filter.cuisineIds, isEmpty);
    await cubit.close();
  });

  // Review 4 #5: an answer for an earlier prefix showed under newer text.
  test('a slow answer for an older prefix is dropped', () async {
    final slow = Completer<Either<Failure, List<String>>>();
    when(
      () => repository.searchSuggestions('p'),
    ).thenAnswer((_) => slow.future);
    when(
      () => repository.searchSuggestions('puff'),
    ).thenAnswer((_) async => const Right(['Puff puff']));
    final cubit = SearchCubit(repository, storage)..queryChanged('p');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    cubit.queryChanged('puff');
    slow.complete(const Right(['Pepper soup']));
    await pumpEventQueue();
    expect(cubit.state.suggestions, isNot(contains('Pepper soup')));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(cubit.state.suggestions, ['Puff puff']);
    await cubit.close();
  });

  test('results of an earlier search never show under a newer query', () async {
    final slow = Completer<Either<Failure, SearchResults>>();
    when(
      () => repository.search('suya', filter: any(named: 'filter')),
    ).thenAnswer((_) => slow.future);
    final filters = Completer<Either<Failure, CatalogFilters>>();
    when(repository.getFilters).thenAnswer((_) => filters.future);
    final cubit = SearchCubit(repository, storage);
    final discovery = cubit.loadDiscovery();
    // A tile search goes out at once...
    final first = cubit.submit(
      'suya',
      filter: const RestaurantFilter(categoryId: 'grill'),
    );
    await pumpEventQueue();
    // ...then a free-text one waits for discovery data before searching:
    // the tile's answer must not land under "jollof" meanwhile.
    final second = cubit.submit('jollof');
    slow.complete(const Right(SearchResults(query: 'suya')));
    await first;
    expect(cubit.state.query, 'jollof');
    expect(cubit.state.results?.query, isNot('suya'));
    filters.complete(const Right(CatalogFilters()));
    await discovery;
    await second;
    expect(cubit.state.results?.query, 'jollof');
    expect(cubit.state.recent, ['jollof', 'suya']);
    expect(storage.getStringList(StorageKeys.recentSearches), [
      'jollof',
      'suya',
    ]);
    await cubit.close();
  });

  // Review 4 #6: a free-text submit waiting for discovery overrode a tile.
  test('a later tile tap wins over a pending free-text submit', () async {
    final cubit = SearchCubit(repository, storage);
    final discovery = cubit.loadDiscovery();
    final text = cubit.submit('jollof');
    await cubit.submit(
      'Breakfast',
      filter: const RestaurantFilter(categoryId: 'breakfast'),
    );
    await discovery;
    await text;
    await pumpEventQueue();
    expect(cubit.state.query, 'Breakfast');
    expect(cubit.state.filter.categoryId, 'breakfast');
    await cubit.close();
  });
}
