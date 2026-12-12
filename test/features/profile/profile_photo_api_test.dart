import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_media_store.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/catalog/data/mock/catalog_mock_api.dart';
import 'package:tavada_eats/features/profile/data/mock/profile_mock_api.dart';

/// Profile photos on the fake backend: uploaded as multipart, stored as
/// files, shown on the account and on the reviews the customer wrote.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const user = 'u_tunde';
  const store = 'mide-lagos';
  const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];
  late Directory dir;
  late MockDatabase db;
  late List<MockRoute> routes;
  var now = DateTime.utc(2026, 12, 11, 9);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('mock_media_test');
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    routes = [
      ...ProfileMockApi(
        db,
        clock: () => now = now.add(const Duration(seconds: 1)),
        media: MockMediaStore(root: () async => dir),
      ).routes,
      ...CatalogMockApi(db).routes,
    ];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<MockResponse> call(
    String method,
    String path, {
    String? userId = user,
    Object? body,
  }) async {
    for (final route in routes) {
      final params = route.match(method, path);
      if (params == null) continue;
      return route.handler(
        MockRequest(
          method: method,
          path: path,
          query: const {},
          headers: {
            if (userId != null) 'Authorization': 'Bearer tk_${userId}_1',
          },
          body: body,
          pathParams: params,
        ),
      );
    }
    throw StateError('No route for $method $path');
  }

  Map<String, dynamic> data(MockResponse res) =>
      (res.body! as Map)['data'] as Map<String, dynamic>;

  FormData photo(List<int> bytes) => FormData.fromMap({
    'photo': MultipartFile.fromBytes(bytes, filename: 'avatar.png'),
  });

  test(
    'an upload becomes the profile photo; the old file is removed',
    () async {
      final first = data(await call('PUT', '/me/avatar', body: photo(png)));
      final firstPath = first['avatar_url'] as String;
      expect(firstPath, startsWith(dir.path));
      expect(File(firstPath).readAsBytesSync(), png);
      expect(first.containsKey('password'), isFalse);

      final second = data(await call('PUT', '/me/avatar', body: photo(png)));
      expect(second['avatar_url'], isNot(firstPath));
      expect(File(firstPath).existsSync(), isFalse);
      expect(
        (await db.findById('auth_users', user))!['avatar_url'],
        second['avatar_url'],
      );
    },
  );

  test('remove goes back to the default avatar and deletes the file', () async {
    final path =
        data(await call('PUT', '/me/avatar', body: photo(png)))['avatar_url']
            as String;
    final removed = data(await call('DELETE', '/me/avatar'));
    expect(removed['avatar_url'], ProfileMockApi.defaultAvatar);
    expect(File(path).existsSync(), isFalse);
  });

  test('guests, non-images and missing files are refused', () async {
    expect(
      (await call(
        'PUT',
        '/me/avatar',
        userId: null,
        body: photo(png),
      )).statusCode,
      401,
    );
    expect(
      (await call(
        'PUT',
        '/me/avatar',
        body: photo(utf8Bytes('hello')),
      )).statusCode,
      422,
    );
    expect(
      (await call('PUT', '/me/avatar', body: {'photo': 'x'})).statusCode,
      422,
    );
    expect(dir.listSync(), isEmpty);
  });

  test('an oversized upload is refused before it is read', () async {
    final big = [...png, ...List<int>.filled(MockMediaStore.maxBytes, 0)];
    final res = await call('PUT', '/me/avatar', body: photo(big));
    expect(res.statusCode, 422);
    expect(
      ((res.body! as Map)['error'] as Map)['code'],
      'photo_too_large',
    );
    expect(dir.listSync(), isEmpty);
  });

  test('the media store never deletes outside its folder', () async {
    final media = MockMediaStore(root: () async => dir);
    final outside = File('${dir.parent.path}/keep_${dir.hashCode}.txt')
      ..writeAsStringSync('x');
    addTearDown(() {
      if (outside.existsSync()) outside.deleteSync();
    });
    final escape = '${dir.path}/../${outside.uri.pathSegments.last}';
    await media.delete(escape);
    await media.delete(outside.path);
    expect(outside.existsSync(), isTrue);
    await expectLater(media.save('../x.png', png), throwsArgumentError);
  });

  test('a new photo shows on the reviews the customer already wrote', () async {
    await call(
      'POST',
      '/restaurants/$store/reviews',
      body: {'rating': 5, 'comment': 'Lovely'},
    );
    final path = data(
      await call('PUT', '/me/avatar', body: photo(png)),
    )['avatar_url'];
    final page = data(await call('GET', '/restaurants/$store/reviews'));
    final reviews = (page['reviews'] as List).cast<Map<String, dynamic>>();
    expect(reviews.first['avatar_url'], path);
    // Everyone else in the fixture has a face too.
    expect(
      reviews.skip(1).map((r) => r['avatar_url']),
      everyElement(startsWith('assets/images/avatars/reviewer_')),
    );
    expect(
      (data(await call('GET', '/restaurants/$store'))['my_review']
          as Map)['avatar_url'],
      path,
    );
  });
}

List<int> utf8Bytes(String s) => s.codeUnits;
