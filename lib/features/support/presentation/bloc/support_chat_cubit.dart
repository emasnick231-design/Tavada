import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/features/support/domain/entities/chat.dart';
import 'package:tavada_eats/features/support/domain/repositories/support_repositories.dart';
import 'package:uuid/uuid.dart';

part 'support_chat_cubit.freezed.dart';

@freezed
abstract class SupportChatState with _$SupportChatState {
  const factory SupportChatState({
    @Default(ViewStatus.initial) ViewStatus status,
    ChatThread? thread,

    /// Messages not yet confirmed by the server (sending or failed).
    @Default([]) List<ChatMessage> pending,
    @Default(false) bool agentTyping,
    Failure? failure,
  }) = _SupportChatState;

  const SupportChatState._();

  List<ChatMessage> get messages => [...?thread?.messages, ...pending];

  SupportAgent? get agent => thread?.agent;
}

/// Live support chat with optimistic sends and a typing indicator while the
/// agent's reply is long-polled.
class SupportChatCubit extends Cubit<SupportChatState> {
  SupportChatCubit(
    this._repository, {
    this.customerName,
    this.retryDelay = const Duration(seconds: 2),
    this.onAgentReplied,
  }) : super(const SupportChatState());

  final SupportChatRepository _repository;
  final String? customerName;

  /// Pause before asking again when waiting for the agent failed.
  final Duration retryDelay;

  /// The agent answered (a reply may have credited the wallet).
  final void Function()? onAgentReplied;
  static const _uuid = Uuid();
  static const _maxReplyAttempts = 3;

  /// A reply long-poll is running; [_pollAgain] asks it to run once more
  /// for messages sent meanwhile. Only one poll is ever in flight.
  bool _awaiting = false;
  bool _pollAgain = false;

  Future<void> load() async {
    emit(state.copyWith(status: ViewStatus.loading, failure: null));
    final result = await _repository.getThread();
    if (isClosed) return;
    emit(
      result.fold(
        (f) => state.copyWith(status: ViewStatus.failure, failure: f),
        (thread) => state.copyWith(status: ViewStatus.success, thread: thread),
      ),
    );
    // The customer spoke last (system lines like "Mollie joined" don't
    // count): the reply was lost (app closed, request failed), ask again.
    final last = state.thread?.messages
        .where((m) => m.author != ChatAuthor.system)
        .lastOrNull;
    if (last != null && last.isMine) unawaited(_awaitReply());
  }

  Future<void> send({String? text, String? imagePath}) async {
    final body = text?.trim();
    if ((body == null || body.isEmpty) && imagePath == null) return;
    final message = ChatMessage(
      id: _uuid.v4(),
      author: ChatAuthor.user,
      createdAt: DateTime.now(),
      text: body == null || body.isEmpty ? null : body,
      imagePath: imagePath,
      deliveryStatus: MessageDeliveryStatus.sending,
    );
    emit(state.copyWith(pending: [...state.pending, message]));
    await _deliver(message);
  }

  Future<void> retry(ChatMessage message) async {
    emit(
      state.copyWith(
        pending: [
          for (final m in state.pending)
            m.id == message.id
                ? m.copyWith(deliveryStatus: MessageDeliveryStatus.sending)
                : m,
        ],
      ),
    );
    await _deliver(message);
  }

  Future<void> _deliver(ChatMessage message) async {
    final result = await _repository.sendMessage(
      messageId: message.id,
      text: message.text,
      imagePath: message.imagePath,
      customerName: customerName,
    );
    if (isClosed) return;
    result.fold(
      (_) => emit(
        state.copyWith(
          pending: [
            for (final m in state.pending)
              m.id == message.id
                  ? m.copyWith(deliveryStatus: MessageDeliveryStatus.failed)
                  : m,
          ],
        ),
      ),
      (thread) {
        emit(
          state.copyWith(
            thread: thread,
            status: ViewStatus.success,
            pending: state.pending.where((m) => m.id != message.id).toList(),
          ),
        );
        unawaited(_awaitReply());
      },
    );
  }

  Future<void> _awaitReply() async {
    if (_awaiting) {
      _pollAgain = true;
      return;
    }
    _awaiting = true;
    emit(state.copyWith(agentTyping: true));
    var failures = 0;
    do {
      _pollAgain = false;
      final result = await _repository.awaitAgentReply(
        customerName: customerName,
      );
      if (isClosed) return;
      final thread = result.toNullable();
      if (thread != null) {
        failures = 0;
        final replied =
            thread.messages.lastOrNull?.author == ChatAuthor.agent &&
            thread.messages.length != state.thread?.messages.length;
        emit(state.copyWith(thread: thread));
        if (replied) onAgentReplied?.call();
      } else if (++failures < _maxReplyAttempts) {
        await Future<void>.delayed(retryDelay * failures);
        if (isClosed) return;
        _pollAgain = true;
      }
    } while (_pollAgain);
    _awaiting = false;
    emit(state.copyWith(agentTyping: false));
  }
}
