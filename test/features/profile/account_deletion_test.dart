import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/support/data/mock/chat_mock_api.dart';

/// Deleting an account erases its support conversation too: the chat
/// document and every message (review-5 #6).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDatabase db;
  late ChatMockApi chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    chat = ChatMockApi(db, typingDelay: (_) => Duration.zero);
  });

  Future<void> say(String userId, String text) async {
    final route = chat.routes.firstWhere(
      (r) => r.match('POST', '/support/chat/messages') != null,
    );
    await route.handler(
      MockRequest(
        method: 'POST',
        path: '/support/chat/messages',
        query: const {},
        headers: {'Authorization': 'Bearer tk_${userId}_1'},
        body: {'text': text},
      ),
    );
  }

  Future<List<Map<String, dynamic>>> messagesOf(String docName) async {
    final doc = docName == 'support_chat'
        ? await db.document(docName)
        : await db.maybeDocument(docName);
    final id = doc?['active_chat_id'];
    if (id == null) return const [];
    return db.where('support_chat_messages', (m) => m['chat_id'] == id);
  }

  test('MockAccounts names chat documents like ChatMockApi', () {
    for (final id in [mockDemoUserId, 'u_123']) {
      expect(MockAccounts.chatDocName(id), ChatMockApi.chatDocName(id));
    }
  });

  test("a deleted account's chat and messages are gone", () async {
    await say('u_abraham', 'I live at 23 Fredrick Ave');
    await say('u_james', 'Hello');
    final abrahamDoc = await db.maybeDocument('support_chat.u_abraham');
    final chatId = abrahamDoc!['active_chat_id'];

    await MockAccounts(db).delete('u_abraham');

    expect(await db.maybeDocument('support_chat.u_abraham'), isNull);
    final leftovers = await db.where(
      'support_chat_messages',
      (m) => m['chat_id'] == chatId,
    );
    expect(leftovers, isEmpty);
    // Other customers keep theirs.
    expect(await messagesOf('support_chat.u_james'), isNotEmpty);
  });

  test("the demo customer's conversation is erased too", () async {
    await say(mockDemoUserId, 'Call me on 07700 900123');
    final chatId = (await db.document('support_chat'))['active_chat_id'];
    expect(await messagesOf('support_chat'), isNotEmpty);

    await MockAccounts(db).delete(mockDemoUserId);

    expect(await messagesOf('support_chat'), isEmpty);
    final leftovers = await db.where(
      'support_chat_messages',
      (m) => m['chat_id'] == chatId,
    );
    expect(leftovers, isEmpty);
  });
}
