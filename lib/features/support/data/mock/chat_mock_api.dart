import 'dart:async';
import 'dart:math' as math;

import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/support/data/mock/support_agent_script.dart';
import 'package:tavada_eats/features/support/data/mock/support_mock_helpers.dart';
import 'package:uuid/uuid.dart';

/// Fake live chat. The conversation is persisted per user (a `support_chat`
/// document per account + the `support_chat_messages` collection) so it
/// survives restarts and never leaks between accounts on the same device.
///
/// `POST /support/chat/reply` behaves like a long-poll: it waits a realistic
/// "typing" time before answering the customer's pending messages. Replies
/// for one chat are produced one at a time, so overlapping polls never answer
/// (or refund) the same messages twice.
///
/// The chat belongs to an account: guests get 401 (the app asks them to sign
/// in), so nothing a guest types is stored on a shared device and no refund
/// is ever promised to someone without a wallet.
class ChatMockApi implements MockApi {
  ChatMockApi(
    this._db, {
    Duration Function(String reply)? typingDelay,
    DateTime Function()? clock,
  }) : _typingDelay = typingDelay ?? _defaultTypingDelay,
       _clock = clock ?? DateTime.now,
       _accounts = MockAccounts(_db);

  final MockDatabase _db;
  final MockAccounts _accounts;
  final Duration Function(String reply) _typingDelay;
  final DateTime Function() _clock;

  static const _uuid = Uuid();
  static const _messages = 'support_chat_messages';

  /// Reply in progress per chat id (see [_reply]).
  final _replying = <Object?, Future<void>>{};

  static Duration _defaultTypingDelay(String reply) =>
      Duration(milliseconds: math.min(2600, 900 + reply.length * 14));

  @override
  List<MockRoute> get routes => [
    MockRoute.get('/support/chat', _thread),
    MockRoute.post('/support/chat/messages', _send),
    MockRoute.post('/support/chat/reply', _reply),
  ];

  String _now([int offsetMicros = 0]) => _clock()
      .toUtc()
      .add(Duration(microseconds: offsetMicros))
      .toIso8601String();

  /// The chat document of the account. The demo customer keeps the fixture
  /// (`assets/mock/support_chat.json`); every other account gets its own
  /// document that starts empty.
  static String chatDocName(String userId) => switch (userId) {
    mockDemoUserId => 'support_chat',
    final id => 'support_chat.$id',
  };

  Future<Map<String, dynamic>> _session(String userId) async {
    final name = chatDocName(userId);
    final doc = name == 'support_chat'
        ? await _db.document(name)
        : await _db.maybeDocument(name) ?? <String, dynamic>{};
    if (doc['active_chat_id'] != null) return doc;
    final started = {...doc, 'active_chat_id': 'chat-${_uuid.v4()}'};
    await _db.saveDocument(name, started);
    return started;
  }

  Future<Map<String, dynamic>> _threadJson(Map<String, dynamic> session) async {
    final id = session['active_chat_id'];
    final messages = await _db.where(_messages, (m) => m['chat_id'] == id)
      ..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    return {'id': id, 'agent': session['agent'], 'messages': messages};
  }

  Future<MockResponse> _thread(MockRequest req) async {
    final userId = req.userId;
    if (userId == null) return MockResponse.unauthorized();
    return MockResponse.ok(await _threadJson(await _session(userId)));
  }

  Future<MockResponse> _send(MockRequest req) async {
    final userId = req.userId;
    if (userId == null) return MockResponse.unauthorized();
    final body = req.json;
    final text = '${body['text'] ?? ''}'.trim();
    final image = '${body['image_path'] ?? ''}';
    if (text.isEmpty && image.isEmpty) {
      return MockResponse.validation('A message needs text or a photo.');
    }
    var session = await _session(userId);
    final chatId = session['active_chat_id'];
    await _db.insert(_messages, {
      'id': '${body['id'] ?? _uuid.v4()}',
      'chat_id': chatId,
      'author': 'user',
      'text': text.isEmpty ? null : text,
      'image_path': image.isEmpty ? null : image,
      'created_at': _now(),
      'answered': false,
    });

    // First message: an agent picks the conversation up.
    if (session['agent'] == null) {
      session = {
        ...session,
        'agent': {
          'name': SupportAgentScript.agentName,
          'avatar_url': SupportAgentScript.agentAvatar,
          'is_online': true,
        },
      };
      await _db.saveDocument(chatDocName(userId), session);
      await _db.insert(_messages, {
        'id': 'sys-${_uuid.v4()}',
        'chat_id': chatId,
        'author': 'system',
        'text': SupportAgentScript.joinedMessage(mockLanguage(req)),
        'created_at': _now(1),
      });
    }
    return MockResponse.ok(await _threadJson(session));
  }

  Future<MockResponse> _reply(MockRequest req) async {
    final userId = req.userId;
    if (userId == null) return MockResponse.unauthorized();
    final chatId = (await _session(userId))['active_chat_id'];
    // One reply at a time per chat: a poll that overlaps another waits for
    // it, then only sees what is still unanswered.
    for (
      var running = _replying[chatId];
      running != null;
      running = _replying[chatId]
    ) {
      // Its own caller gets its error; this poll just goes next.
      await running.catchError((Object _) {});
    }
    final reply = _answerPending(req, userId);
    _replying[chatId] = reply;
    try {
      await reply;
    } finally {
      unawaited(_replying.remove(chatId));
    }
    return MockResponse.ok(await _threadJson(await _session(userId)));
  }

  Future<void> _answerPending(MockRequest req, String userId) async {
    final session = await _session(userId);
    final chatId = session['active_chat_id'];
    final pending = await _db.where(
      _messages,
      (m) =>
          m['chat_id'] == chatId &&
          m['author'] == 'user' &&
          m['answered'] == false,
    );
    if (pending.isEmpty) return;

    final lang = mockLanguage(req);
    final reply = SupportAgentScript.reply(
      pendingText: pending.map((m) => m['text'] ?? '').join(' '),
      hasPhoto: pending.any((m) => m['image_path'] != null),
      lang: lang,
      customerName: req.json['customer_name'] as String?,
      // One goodwill refund per conversation.
      alreadyRefunded: session['refunded'] == true,
      orderArrivesIn: await _nextArrival(userId),
    );
    await Future<void>.delayed(_typingDelay(reply.text));

    for (final m in pending) {
      await _db.update(_messages, '${m['id']}', {'answered': true});
    }
    await _db.insert(_messages, {
      'id': 'agent-${_uuid.v4()}',
      'chat_id': chatId,
      'author': 'agent',
      'author_name': SupportAgentScript.agentName,
      'text': reply.text,
      'created_at': _now(),
    });
    if (reply.walletCredit > 0) {
      await _db.saveDocument(chatDocName(userId), {
        ...await _session(userId),
        'refunded': true,
      });
      await _creditWallet(userId, reply.walletCredit);
    }
  }

  /// Time left until the caller's order on its way arrives, `null` when
  /// none is (orders arrive at `estimated_arrival`).
  Future<Duration?> _nextArrival(String userId) async {
    final now = _clock();
    Duration? next;
    for (final order in await _db.where(
      'orders',
      (o) => o['live'] == true && MockAccounts.owns(o, userId),
    )) {
      final at = DateTime.tryParse('${order['estimated_arrival']}');
      if (at == null || order['status'] == 'cancelled') continue;
      final left = at.difference(now);
      if (left > Duration.zero && (next == null || left < next)) next = left;
    }
    return next;
  }

  /// Refunds land in the caller's own wallet ([MockAccounts]).
  Future<void> _creditWallet(String userId, double amount) async {
    await _accounts.modify(userId, (doc) {
      final wallet = Map<String, dynamic>.from(
        (doc['wallet'] as Map?) ?? const {},
      );
      final balance = (wallet['balance'] as num?)?.toDouble() ?? 0;
      wallet['balance'] = ((balance + amount) * 100).round() / 100;
      return {...doc, 'wallet': wallet};
    });
    await _db.insert('wallet_transactions', {
      'id': 'wt-${_uuid.v4().substring(0, 8)}',
      'user_id': userId,
      'type': 'refund',
      'amount': amount,
      'description': SupportAgentScript.refundReason,
      'created_at': _now(),
    });
  }
}
