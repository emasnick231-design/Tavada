import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/app/router/app_router.dart';
import 'package:tavada_eats/app/router/app_routes.dart';
import 'package:tavada_eats/core/models/delivery_address.dart';
import 'package:tavada_eats/core/models/geo_point.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';

import '../helpers/helpers.dart';

class _MockSecureStorage extends Mock implements SecureStorage {}

const _address = DeliveryAddress(
  id: 'home',
  line1: '12 Peckham High Street',
  city: 'London',
  location: GeoPoint(latitude: 51.4656, longitude: -0.0843),
);

const _user = UserProfile(
  id: 'u_vanessa',
  firstName: 'Vanessa',
  lastName: 'Okoro',
  email: 'emasnick231@gmail.com',
);

void main() {
  late SessionCubit session;
  late GoRouter router;

  setUp(() {
    buildTestHydratedStorage();
    final secure = _MockSecureStorage();
    when(
      () => secure.writeTokens(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    session = SessionCubit(secure);
    router = AppRouter(session).router;
  });

  tearDown(() async {
    router.dispose();
    await session.close();
  });

  Future<RouteMatchList> open(WidgetTester tester, String link) async {
    await tester.pumpWidget(const SizedBox());
    return router.routeInformationParser.parseRouteInformationWithDependencies(
      RouteInformation(uri: Uri.parse(link)),
      tester.element(find.byType(SizedBox)),
    );
  }

  Future<void> signIn() =>
      session.signIn(user: _user, accessToken: 'tk_u_vanessa_1');

  group('signed in', () {
    setUp(() async {
      await signIn();
      session.setAddress(_address);
    });

    testWidgets('links open the matching screen', (tester) async {
      final links = {
        'tavada://restaurant/mide-lagos': '/restaurant/mide-lagos',
        'tavada-dev://order/17948063': '/orders/17948063',
        'https://tavada.app/order/17948063': '/orders/17948063',
        'tavada://search?q=jollof': '/search?q=jollof',
      };
      for (final MapEntry(key: link, value: location) in links.entries) {
        final match = await open(tester, link);
        expect(match.isError, isFalse, reason: link);
        expect(match.uri.toString(), location, reason: link);
      }
    });
  });

  group('guest', () {
    setUp(() {
      session
        ..continueAsGuest()
        ..setAddress(_address);
    });

    testWidgets('public links open straight away', (tester) async {
      final match = await open(tester, 'tavada://restaurant/mide-lagos');
      expect(match.uri.toString(), '/restaurant/mide-lagos');
    });

    testWidgets('an order link asks to log in and remembers the order', (
      tester,
    ) async {
      final match = await open(tester, 'tavada://order/17948063');
      expect(match.uri.path, AppRoutes.login);
      expect(match.uri.queryParameters['from'], '/orders/17948063');
    });
  });

  testWidgets('fresh launch, signed out: welcome → log in → the order', (
    tester,
  ) async {
    // Fresh install: welcome first, keeping the target.
    var match = await open(tester, 'https://tavada.app/order/17948063');
    expect(match.uri.path, AppRoutes.welcome);
    var from = match.uri.queryParameters[AppRoutes.fromParam];
    expect(from, '/orders/17948063');

    session
      ..continueAsGuest()
      ..setAddress(_address);
    match = await open(tester, AppRoutes.afterOnboarding(from));
    expect(match.uri.path, AppRoutes.login);
    from = match.uri.queryParameters['from'];
    expect(from, '/orders/17948063');

    await signIn();
    match = await open(tester, from!);
    expect(match.isError, isFalse);
    expect(match.uri.toString(), '/orders/17948063');
  });

  testWidgets('malformed and unknown links show the not-found page', (
    tester,
  ) async {
    await signIn();
    session.setAddress(_address);
    for (final link in [
      'tavada://restaurant/bad%20id',
      'tavada://order',
      'tavada://wallet',
      'https://tavada.app/account/wallet/add-money',
      'tavada://search?q=${'x' * 200}',
    ]) {
      final match = await open(tester, link);
      expect(match.isError, isTrue, reason: link);
      expect(match.uri.path, AppRoutes.notFound, reason: link);
    }
  });

  testWidgets('a malformed link is not found even before welcome', (
    tester,
  ) async {
    final match = await open(tester, 'tavada://restaurant/..%2F..');
    expect(match.isError, isTrue);
    expect(match.uri.path, AppRoutes.notFound);
  });
}
