import 'package:flutter_test/flutter_test.dart';
import 'package:tavada_eats/app/router/app_routes.dart';
import 'package:tavada_eats/app/router/deep_links.dart';

String? open(String link) => DeepLinks.location(Uri.parse(link));

void main() {
  group('custom scheme', () {
    test('maps restaurant, order and search onto the app routes', () {
      expect(open('tavada://restaurant/mide-lagos'), '/restaurant/mide-lagos');
      expect(open('tavada://order/17948063'), '/orders/17948063');
      expect(open('tavada://search?q=jollof'), '/search?q=jollof');
    });

    test('works with every flavour scheme', () {
      for (final scheme in DeepLinks.schemes) {
        expect(
          open('$scheme://restaurant/enish'),
          AppRoutes.restaurant('enish'),
        );
      }
    });

    test('accepts the empty-host form shared by older builds', () {
      expect(open('tavada:///restaurant/mide-lagos'), '/restaurant/mide-lagos');
    });

    test('ignores a trailing slash', () {
      expect(open('tavada://restaurant/mide-lagos/'), '/restaurant/mide-lagos');
      expect(open('tavada://search/?q=suya'), '/search?q=suya');
    });
  });

  group('https', () {
    test('maps the same shapes on tavada.app', () {
      expect(
        open('https://tavada.app/restaurant/mide-lagos'),
        '/restaurant/mide-lagos',
      );
      expect(open('https://tavada.app/order/17948063'), '/orders/17948063');
      expect(
        open('https://tavada.app/search?q=jollof%20rice'),
        AppRoutes.searchFor('jollof rice'),
      );
    });

    test('the shared restaurant link opens that restaurant', () {
      final link = DeepLinks.restaurant('mide-lagos');
      expect(link.toString(), 'https://tavada.app/restaurant/mide-lagos');
      expect(DeepLinks.location(link), AppRoutes.restaurant('mide-lagos'));
    });
  });

  group('search query', () {
    test('is trimmed and kept intact', () {
      final location = open('tavada://search?q=%20egusi%20%26%20pounded%20yam');
      expect(Uri.parse(location!).queryParameters['q'], 'egusi & pounded yam');
    });

    test('missing or blank opens plain search', () {
      expect(open('tavada://search'), AppRoutes.search);
      expect(open('tavada://search?q='), AppRoutes.search);
      expect(open('tavada://search?q=%20%20'), AppRoutes.search);
    });

    test('too long or with control characters is rejected', () {
      final long = 'a' * (DeepLinks.maxQueryLength + 1);
      expect(open('tavada://search?q=$long'), AppRoutes.notFound);
      expect(open('tavada://search?q=suya%0Apalace'), AppRoutes.notFound);
      expect(
        open('tavada://search?q=${'a' * DeepLinks.maxQueryLength}'),
        isNot(AppRoutes.notFound),
      );
    });
  });

  test('in-app locations are left alone', () {
    for (final location in ['/home', '/restaurant/enish', '/search?q=x']) {
      expect(open(location), isNull);
    }
  });

  test('malformed or unknown links go to not found', () {
    for (final link in [
      // Unknown paths.
      'tavada://',
      'tavada://home',
      'tavada://account/wallet/add-money',
      'tavada://orders/17948063',
      'https://tavada.app/',
      'https://tavada.app/auth/login',
      // Missing, extra or invalid ids.
      'tavada://restaurant',
      'tavada://order/',
      'tavada://restaurant/mide-lagos/reviews',
      'tavada://restaurant/%2E%2E',
      'tavada://restaurant/-leading-dash',
      'tavada://restaurant/semi;colon',
      'tavada://restaurant/%zz',
      'tavada://order/${'1' * 65}',
      // Someone else's links.
      'http://tavada.app/restaurant/enish',
      'https://evil.test/restaurant/enish',
      'https://tavada.app.evil.test/restaurant/enish',
      'otherapp://restaurant/enish',
    ]) {
      expect(open(link), AppRoutes.notFound, reason: link);
    }
  });
}
