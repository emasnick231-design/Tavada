import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/models/delivery_address.dart';
import 'package:tavada_eats/core/models/geo_point.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/session/user_data_vault.dart';
import 'package:tavada_eats/core/storage/local_storage.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';
import 'package:tavada_eats/features/cart/presentation/bloc/cart_bloc.dart';

import '../helpers/helpers.dart';

class _MockKeychain extends Mock implements FlutterSecureStorage {}

const _abraham = UserProfile(
  id: 'u_abraham',
  firstName: 'Abraham',
  lastName: 'Emas',
  email: 'abraham@mail.com',
);

const _james = UserProfile(
  id: 'u_james',
  firstName: 'James',
  lastName: 'Doe',
  email: 'james@mail.com',
);

const _home = DeliveryAddress(
  id: 'home',
  line1: '23, Fredrick Avenue',
  city: 'London',
  location: GeoPoint(latitude: 51.474, longitude: -0.069),
);

const _office = DeliveryAddress(
  id: 'office',
  line1: '1 Marina Road',
  city: 'Lagos',
  location: GeoPoint(latitude: 6.45, longitude: 3.39),
);

/// Signing out removes everything about a customer from the device's app
/// state; only signing in again as that customer brings it back.
void main() {
  late UserDataVault vault;
  late SessionCubit session;

  setUp(() async {
    buildTestHydratedStorage();
    SharedPreferences.setMockInitialValues({});
    vault = UserDataVault(LocalStorage(await SharedPreferences.getInstance()));
    final keychain = _MockKeychain();
    when(
      () => keychain.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => keychain.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
    session = SessionCubit(SecureStorage(keychain), vault: vault);
  });

  tearDown(() => session.close());

  Future<void> signIn(UserProfile user) =>
      session.signIn(user: user, accessToken: 'tk_${user.id}_1');

  test('sign out removes the address; the next user starts clean', () async {
    await signIn(_abraham);
    session.setAddress(_home);

    await session.signOut();
    expect(session.state.address, isNull);
    expect(session.state.needsAddress, isTrue);

    await signIn(_james);
    expect(session.state.address, isNull);
  });

  test('signing back in brings the address back', () async {
    await signIn(_abraham);
    session.setAddress(_home);
    await session.signOut();

    await signIn(_james);
    session.setAddress(_office);
    await session.signOut();

    await signIn(_abraham);
    expect(session.state.address, _home);
  });

  test('a guest who picked an address keeps it when signing in', () async {
    session
      ..continueAsGuest()
      ..setAddress(_office);
    await signIn(_james);
    expect(session.state.address, _office);
  });

  test('a deleted account leaves nothing behind', () async {
    await signIn(_abraham);
    session.setAddress(_home);
    await vault.forget(_abraham.id);
    await session.signOut();

    await signIn(_abraham);
    expect(session.state.address, isNull);
  });

  test('a saved basket is restored without dropping current items', () async {
    final current = CartBloc();
    addTearDown(current.close);

    final json = const CartState().copyWith(lastAddedLineId: 'x').toJson();
    await vault.saveBasket(_abraham.id, json);

    current.add(CartRestored(vault.basket(_abraham.id)!));
    await Future<void>.delayed(Duration.zero);
    expect(current.state.lastAddedLineId, 'x');
  });

  test('recent searches are kept per user', () async {
    await vault.saveRecentSearches(_abraham.id, ['jollof', 'suya']);
    expect(vault.recentSearches(_abraham.id), ['jollof', 'suya']);
    expect(vault.recentSearches(_james.id), isEmpty);
  });
}
