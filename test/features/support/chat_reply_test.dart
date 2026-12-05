import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/support/data/mock/chat_mock_api.dart';
import 'package:tavada_eats/features/support/data/mock/support_agent_script.dart';
import 'package:tavada_eats/features/support/domain/entities/chat.dart';
import 'package:tavada_eats/features/support/domain/repositories/support_repositories.dart';
import 'package:tavada_eats/features/support/presentation/bloc/support_chat_cubit.dart';

class _MockChatRepository extends Mock implements SupportChatRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatMockApi', () {
    late MockDatabase db;
    late ChatMockApi api;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = MockDatabase(
        bundle: rootBundle,
        prefs: await SharedPreferences.getInstance(),
      );
      api = ChatMockApi(
        db,
        typingDelay: (_) => const Duration(milliseconds: 30),
      );
    });

    Future<MockResponse> call(
      String path, {
      String? userId,
      Map<String, dynamic>? body,
    }) async {
      final method = path == '/support/chat' ? 'GET' : 'POST';
      final route = api.routes.firstWhere((r) => r.match(method, path) != null);
      return route.handler(
        MockRequest(
          method: method,
          path: path,
          query: const {},
          headers: {
            if (userId != null) 'Authorization': 'Bearer tk_${userId}_1',
          },
          body: body ?? const {},
        ),
      );
    }

    List<Map<String, dynamic>> messages(MockResponse res) =>
        ((((res.body! as Map)['data'] as Map)['messages']) as List)
            .cast<Map<String, dynamic>>();

    Future<double> balance(String userId) async =>
        ((await MockAccounts(db).load(userId))['wallet'] as Map)['balance']
            as double;

    // Review 3 #1: overlapping polls answered (and refunded) twice.
    test('overlapping reply polls answer and refund once', () async {
      const user = 'u_abraham';
      final before = await balance(user);
      await call(
        '/support/chat/messages',
        userId: user,
        body: {'text': 'items are missing'},
      );
      final first = call('/support/chat/reply', userId: user);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await call(
        '/support/chat/messages',
        userId: user,
        body: {'text': 'and the drink was wrong'},
      );
      final second = call('/support/chat/reply', userId: user);
      await Future.wait([first, second]);

      final thread = messages(await call('/support/chat', userId: user));
      final agent = thread.where((m) => m['author'] == 'agent').toList();
      expect(agent, hasLength(2));
      expect(agent.map((m) => m['text']).toSet(), hasLength(2));
      expect(thread.where((m) => m['answered'] == false), isEmpty);
      expect(await balance(user), before + 5);
    });

    // Review 1 #4 / review 3 #2: guests shared one stored chat and were
    // promised refunds that never landed.
    test('guests cannot chat', () async {
      expect((await call('/support/chat')).statusCode, 401);
      final sent = await call(
        '/support/chat/messages',
        body: {'text': 'missing'},
      );
      expect(sent.statusCode, 401);
      expect((await call('/support/chat/reply')).statusCode, 401);
      expect(await db.collection('support_chat_messages'), isEmpty);
    });

    test('"where is my order" quotes the live order', () async {
      const user = 'u_abraham';
      await db.insert('orders', {
        'id': 'o1',
        'user_id': user,
        'live': true,
        'status': 'placed',
        'estimated_arrival': DateTime.now()
            .add(const Duration(minutes: 3))
            .toIso8601String(),
      });
      await call(
        '/support/chat/messages',
        userId: user,
        body: {'text': 'where is my food'},
      );
      final reply = messages(
        await call('/support/chat/reply', userId: user),
      ).lastWhere((m) => m['author'] == 'agent');
      expect(reply['text'], contains('about 3 minutes'));
    });
  });

  group('SupportAgentScript', () {
    test('no number when nothing is on its way', () {
      final reply = SupportAgentScript.reply(
        pendingText: 'where is it',
        hasPhoto: false,
        lang: 'en',
      );
      expect(reply.text, isNot(contains('minute')));
    });

    test('no second refund in one conversation', () {
      final reply = SupportAgentScript.reply(
        pendingText: 'something is missing',
        hasPhoto: false,
        lang: 'en',
        alreadyRefunded: true,
      );
      expect(reply.walletCredit, 0);
      expect(reply.text, contains('already'));
    });
  });

  group('SupportChatCubit', () {
    ChatMessage message(String id, ChatAuthor author) => ChatMessage(
      id: id,
      author: author,
      createdAt: DateTime(2026),
      text: id,
    );

    // Review 3 #4: "Mollie joined" sorts after the first message, so a lost
    // first reply was never asked for again.
    test('reopening resumes a reply after the joined line', () async {
      final repository = _MockChatRepository();
      final waiting = ChatThread(
        id: 'c',
        messages: [
          message('hi', ChatAuthor.user),
          message('joined', ChatAuthor.system),
        ],
      );
      when(repository.getThread).thenAnswer((_) async => Right(waiting));
      when(
        () => repository.awaitAgentReply(
          customerName: any(named: 'customerName'),
        ),
      ).thenAnswer(
        (_) async => Right(
          waiting.copyWith(
            messages: [...waiting.messages, message('a', ChatAuthor.agent)],
          ),
        ),
      );
      final replied = <void>[];
      final cubit = SupportChatCubit(
        repository,
        onAgentReplied: () => replied.add(null),
      );
      await cubit.load();
      await pumpEventQueue();
      verify(
        () => repository.awaitAgentReply(
          customerName: any(named: 'customerName'),
        ),
      ).called(1);
      expect(cubit.state.messages.last.author, ChatAuthor.agent);
      expect(cubit.state.agentTyping, isFalse);
      expect(replied, hasLength(1));
      await cubit.close();
    });

    test('only one reply poll runs at a time and failures retry', () async {
      final repository = _MockChatRepository();
      const thread = ChatThread(id: 'c');
      when(
        () => repository.sendMessage(
          messageId: any(named: 'messageId'),
          text: any(named: 'text'),
          imagePath: any(named: 'imagePath'),
          customerName: any(named: 'customerName'),
        ),
      ).thenAnswer((_) async => const Right(thread));
      final polls = <Completer<Either<Failure, ChatThread>>>[];
      when(
        () => repository.awaitAgentReply(
          customerName: any(named: 'customerName'),
        ),
      ).thenAnswer((_) {
        final c = Completer<Either<Failure, ChatThread>>();
        polls.add(c);
        return c.future;
      });
      final cubit = SupportChatCubit(repository, retryDelay: Duration.zero);
      await cubit.send(text: 'one');
      await cubit.send(text: 'two');
      expect(polls, hasLength(1));
      // The running poll fails: it is retried once, and that retry also
      // covers the second message.
      polls[0].complete(const Left(NetworkFailure()));
      await pumpEventQueue();
      expect(polls, hasLength(2));
      polls[1].complete(const Right(thread));
      await pumpEventQueue();
      expect(polls, hasLength(2));
      expect(cubit.state.agentTyping, isFalse);
      await cubit.close();
    });
  });
}
