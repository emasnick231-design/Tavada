import 'package:tavada_eats/core/network/mock/mock_database.dart';

/// Fake backend storage for reviews written by customers in the app.
///
/// Every review belongs to an account (`user_id`) and a store
/// (`restaurant_id`); a customer has at most one review per store, so
/// writing again edits it. Records live in the `user_reviews` collection
/// (`assets/mock/user_reviews.json` starts empty), persist across restarts,
/// and are erased with the account (`MockAccounts.delete`).
class UserReviewsStore {
  UserReviewsStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final MockDatabase _db;
  final DateTime Function() _clock;

  static const collection = 'user_reviews';
  static const maxCommentLength = 500;

  /// Reviews of [restaurantId], newest first.
  Future<List<Map<String, dynamic>>> forRestaurant(String restaurantId) async =>
      (await _db.where(collection, (r) => r['restaurant_id'] == restaurantId))
        ..sort(
          (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
        );

  /// Every store's customer reviews, grouped by store id.
  Future<Map<String, List<Map<String, dynamic>>>> byRestaurant() async {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final r in await _db.collection(collection)) {
      grouped.putIfAbsent('${r['restaurant_id']}', () => []).add(r);
    }
    return grouped;
  }

  Future<Map<String, dynamic>?> mine(String userId, String restaurantId) async {
    final found = await _db.where(
      collection,
      (r) => r['user_id'] == userId && r['restaurant_id'] == restaurantId,
    );
    return found.isEmpty ? null : found.first;
  }

  /// Creates or edits the review of [userId] for [restaurantId]. Editing
  /// keeps the original date and avatar; it bumps `updated_at`.
  Future<Map<String, dynamic>> save({
    required String userId,
    required String restaurantId,
    required String authorName,
    required int rating,
    required String comment,
  }) => _db.transaction(() async {
    final now = _clock().toUtc().toIso8601String();
    final existing = await mine(userId, restaurantId);
    if (existing != null) {
      return (await _db.update(collection, '${existing['id']}', {
        'rating': rating,
        'comment': comment,
        'author_name': authorName,
        'updated_at': now,
      }))!;
    }
    return _db.insert(collection, {
      'user_id': userId,
      'restaurant_id': restaurantId,
      'author_name': authorName,
      'rating': rating,
      'comment': comment,
      'created_at': now,
      'avatar_seed': userId.hashCode.abs() % 97,
    });
  });

  /// The current name and photo of every account in [records], by user id.
  Future<Map<String, ReviewAuthor>> authorsOf(
    Iterable<Map<String, dynamic>> records,
  ) async {
    final ids = {for (final r in records) '${r['user_id']}'};
    if (ids.isEmpty) return const {};
    final users = await _db.where('auth_users', (u) => ids.contains(u['id']));
    return {for (final u in users) '${u['id']}': ReviewAuthor.fromUser(u)};
  }

  /// Deletes the review of [userId] for [restaurantId]; `false` if none.
  Future<bool> delete(String userId, String restaurantId) async =>
      await _db.removeWhere(
        collection,
        (r) => r['user_id'] == userId && r['restaurant_id'] == restaurantId,
      ) >
      0;

  /// A record as the public API shows it: no `user_id`, plus whether it is
  /// the caller's own. [author] is the writer's account as it is now, so a
  /// new name or profile photo shows on reviews they already wrote.
  static Map<String, dynamic> toJson(
    Map<String, dynamic> record, {
    String? viewerId,
    ReviewAuthor? author,
  }) => {
    'id': record['id'],
    'author_name': author?.name ?? record['author_name'],
    'avatar_url': ?author?.avatarUrl,
    'rating': record['rating'],
    'comment': record['comment'],
    'created_at': record['created_at'],
    'avatar_seed': record['avatar_seed'] ?? 0,
    'is_mine': viewerId != null && record['user_id'] == viewerId,
  };
}

/// How a review's writer appears: "Tunde B." and their profile photo.
class ReviewAuthor {
  const ReviewAuthor({required this.name, this.avatarUrl});

  factory ReviewAuthor.fromUser(Map<String, dynamic> user) {
    final first = '${user['first_name'] ?? ''}'.trim();
    final last = '${user['last_name'] ?? ''}'.trim();
    final avatar = '${user['avatar_url'] ?? ''}';
    return ReviewAuthor(
      name: first.isEmpty
          ? 'Tavada customer'
          : last.isEmpty
          ? first
          : '$first ${last[0].toUpperCase()}.',
      avatarUrl: avatar.isEmpty ? null : avatar,
    );
  }

  final String name;
  final String? avatarUrl;
}
