import 'package:tavada_eats/app/router/app_routes.dart';

abstract final class DeepLinks {
  // One scheme per flavour so side-by-side installs don't fight over links.
  static const schemes = {'tavada', 'tavada-stg', 'tavada-dev'};
  static const webHost = 'tavada.app';
  static const maxQueryLength = 100;

  static final _id = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');
  static final _controlCharacters = RegExp(r'[\x00-\x1F\x7F]');

  static Uri restaurant(String id) => Uri.https(webHost, '/restaurant/$id');

  /// Returns null for in-app locations (no scheme).
  static String? location(Uri uri) {
    if (!uri.hasScheme) return null;
    final segments = _segments(uri);
    if (segments == null) return AppRoutes.notFound;
    final location = switch (segments) {
      ['restaurant', final id] when _id.hasMatch(id) => AppRoutes.restaurant(
        id,
      ),
      ['order', final id] when _id.hasMatch(id) => AppRoutes.order(id),
      ['search'] => _search(uri.queryParameters[AppRoutes.searchQueryParam]),
      _ => null,
    };
    return location ?? AppRoutes.notFound;
  }

  // In tavada://restaurant/x the first segment ends up as the host.
  static List<String>? _segments(Uri uri) {
    final List<String> segments;
    if (schemes.contains(uri.scheme)) {
      segments = [uri.host, ...uri.pathSegments];
    } else if (uri.scheme == 'https' && uri.host == webHost) {
      segments = uri.pathSegments;
    } else {
      return null;
    }
    return segments.where((s) => s.isNotEmpty).toList();
  }

  static String? _search(String? query) {
    final text = query?.trim() ?? '';
    if (text.isEmpty) return AppRoutes.search;
    if (text.length > maxQueryLength || text.contains(_controlCharacters)) {
      return null;
    }
    return AppRoutes.searchFor(text);
  }
}
