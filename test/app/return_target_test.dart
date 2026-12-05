import 'package:flutter_test/flutter_test.dart';
import 'package:tavada_eats/app/router/app_routes.dart';

/// A cold-start deep link survives the welcome / location detour
/// (review-6 #2).
void main() {
  test('the original target is carried in `from`', () {
    final to = AppRoutes.withReturnTo(
      AppRoutes.welcome,
      Uri.parse('/restaurant/mide-lagos'),
    );
    final from = Uri.parse(to).queryParameters[AppRoutes.fromParam];
    expect(from, '/restaurant/mide-lagos');
    expect(AppRoutes.afterOnboarding(from), '/restaurant/mide-lagos');
  });

  test('home and onboarding screens are not worth returning to', () {
    expect(
      AppRoutes.withReturnTo(AppRoutes.welcome, Uri.parse(AppRoutes.home)),
      AppRoutes.welcome,
    );
    for (final from in [
      null,
      '',
      AppRoutes.welcome,
      AppRoutes.login,
      AppRoutes.locationIntro,
      AppRoutes.splash,
    ]) {
      expect(AppRoutes.afterOnboarding(from), AppRoutes.home);
    }
  });

  test('external or malformed targets are ignored', () {
    for (final from in ['https://evil.test', '//evil.test/x', 'restaurant']) {
      expect(AppRoutes.returnTarget(from), isNull);
    }
  });
}
