import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:tavada_eats/features/catalog/domain/entities/discovery.dart';
import 'package:tavada_eats/features/catalog/domain/entities/menu.dart';
import 'package:tavada_eats/features/catalog/domain/entities/restaurant.dart';
import 'package:tavada_eats/features/catalog/domain/entities/restaurant_filter.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/catalog/domain/repositories/catalog_repository.dart';

/// No entity cache here: responses are cached by the HTTP layer
/// (`CacheInterceptor`), which is keyed per user and wiped on sign-out. A
/// map of restaurants kept here outlived both, so it could show a previous
/// customer's `my_review` to the next account.
class CatalogRepositoryImpl implements CatalogRepository {
  CatalogRepositoryImpl(this._remote);

  final CatalogRemoteDataSource _remote;

  @override
  FutureResult<HomeFeed> getHomeFeed({bool forceRefresh = false}) =>
      guard(() => _remote.fetchHomeFeed(forceRefresh: forceRefresh));

  @override
  FutureResult<List<Restaurant>> getRestaurants({
    RestaurantFilter filter = const RestaurantFilter(),
    bool forceRefresh = false,
  }) => guard(
    () => _remote.fetchRestaurants(filter, forceRefresh: forceRefresh),
  );

  @override
  FutureResult<List<Restaurant>> getFeaturedStores() =>
      guard(_remote.fetchFeatured);

  @override
  FutureResult<Restaurant> getRestaurant(String id) =>
      guard(() => _remote.fetchRestaurant(id));

  @override
  FutureResult<List<MenuSection>> getMenu(String restaurantId) =>
      guard(() => _remote.fetchMenu(restaurantId));

  @override
  FutureResult<MenuItem> getMenuItem({
    required String restaurantId,
    required String itemId,
  }) => guard(() => _remote.fetchMenuItem(restaurantId, itemId));

  @override
  FutureResult<List<MenuItem>> getPopularItems({
    String? restaurantId,
    int limit = 8,
  }) => guard(
    () => _remote.fetchPopularItems(restaurantId: restaurantId, limit: limit),
  );

  @override
  FutureResult<List<Category>> getCategories() =>
      guard(_remote.fetchCategories);

  @override
  FutureResult<CatalogFilters> getFilters() => guard(_remote.fetchFilters);

  @override
  FutureResult<ReviewPage> getReviews(String restaurantId, {int page = 1}) =>
      guard(() => _remote.fetchReviews(restaurantId, page: page));

  @override
  FutureResult<Review> saveReview(
    String restaurantId, {
    required int rating,
    required String comment,
  }) => guard(
    () => _remote.saveReview(restaurantId, rating: rating, comment: comment),
  );

  @override
  FutureResult<Unit> deleteMyReview(String restaurantId) => guard(() async {
    await _remote.deleteMyReview(restaurantId);
    return unit;
  });

  @override
  FutureResult<SearchResults> search(
    String query, {
    RestaurantFilter filter = const RestaurantFilter(),
  }) => guard(() => _remote.search(query, filter));

  @override
  FutureResult<List<String>> searchSuggestions(String query) =>
      guard(() => _remote.suggestions(query));
}
