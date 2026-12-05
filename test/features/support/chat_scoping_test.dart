import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/support/data/mock/chat_mock_api.dart';

/// The support chat belongs to the signed-in account: a second user on the
/// same device must never see the first user's conversation.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDatabase db;
  late ChatMockApi api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    api = ChatMockApi(db, typingDelay: (_) => Duration.zero);
  });

  MockRequest request(
    String method,
    String path,
    String userId, [
    Map<String, dynamic>? body,
  ]) => MockRequest(
    method: method,
    path: path,
    query: const {},
    headers: {'Authorization': 'Bearer tk_${userId}_1'},
    body: body,
  );

  Future<List<dynamic>> messagesOf(String userId) async {
    final route = api.routes.firstWhere(
      (r) => r.match('GET', '/support/chat') != null,
    );
    final res = await route.handler(request('GET', '/support/chat', userId));
    return ((res.body! as Map)['data'] as Map)['messages'] as List;
  }

  test("a new user does not see another user's chat", () async {
    final send = api.routes.firstWhere(
      (r) => r.match('POST', '/support/chat/messages') != null,
    );
    await send.handler(
      request('POST', '/support/chat/messages', 'u_abraham', {
        'text': 'My order is late',
      }),
    );

    expect(await messagesOf('u_abraham'), isNotEmpty);
    expect(await messagesOf('u_james'), isEmpty);
  });
}
