import 'package:meta/meta.dart';

/// How long a GET response may be served from the cache.
///
/// Data sources pick a policy per endpoint, because they know how quickly
/// their data goes stale. A request without one is never cached.
///
/// ```dart
/// _client.get(CatalogEndpoints.categories, cache: CachePolicy.reference);
/// _client.get(CatalogEndpoints.homeFeed,
///     cache: CachePolicy.catalog.refreshed(force: forceRefresh));
/// ```
@immutable
class CachePolicy {
  const CachePolicy({
    required this.maxAge,
    this.maxStale = const Duration(days: 7),
    this.persist = true,
    this.keepOnWrite = false,
    this.forceRefresh = false,
  });

  /// Reference data that barely changes (categories, cuisines, filters,
  /// help articles). Kept on disk, so it is there at once on a cold start.
  static const reference = CachePolicy(
    maxAge: Duration(hours: 12),
    keepOnWrite: true,
  );

  /// Browsable catalog (restaurants, menus, the home feed): fresh enough
  /// for a few minutes, and on disk so the app still opens offline.
  static const catalog = CachePolicy(maxAge: Duration(minutes: 5));

  /// Fast-moving lists (reviews, search): only long enough to make going
  /// back and forth instant. Memory only.
  static const live = CachePolicy(
    maxAge: Duration(seconds: 45),
    maxStale: Duration(hours: 1),
    persist: false,
  );

  /// Key under which the policy travels in Dio's `RequestOptions.extra`.
  static const extraKey = 'tavada.cache_policy';

  /// How long a stored response counts as fresh and is served without
  /// asking the network.
  final Duration maxAge;

  /// How old a stored response may be and still be served when the network
  /// is unreachable.
  final Duration maxStale;

  /// Whether the response is also written to disk. Off, it lives in memory
  /// for this run of the app only.
  final bool persist;

  /// Whether the entry survives the invalidation that follows every
  /// successful write (a review, an order, a profile change). Only for data
  /// no write in the app can change.
  final bool keepOnWrite;

  /// Skips the fresh-cache lookup (pull to refresh) but still stores the
  /// answer, and still falls back to the stored copy when offline.
  final bool forceRefresh;

  /// This policy, bypassing fresh entries when [force] is true.
  CachePolicy refreshed({required bool force}) => force == forceRefresh
      ? this
      : CachePolicy(
          maxAge: maxAge,
          maxStale: maxStale,
          persist: persist,
          keepOnWrite: keepOnWrite,
          forceRefresh: force,
        );

  @override
  bool operator ==(Object other) =>
      other is CachePolicy &&
      other.maxAge == maxAge &&
      other.maxStale == maxStale &&
      other.persist == persist &&
      other.keepOnWrite == keepOnWrite &&
      other.forceRefresh == forceRefresh;

  @override
  int get hashCode =>
      Object.hash(maxAge, maxStale, persist, keepOnWrite, forceRefresh);
}
