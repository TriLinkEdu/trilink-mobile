import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/chat_realtime_service.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import 'chat_conversation_state.dart';

export 'chat_conversation_state.dart';

class ChatConversationCubit extends Cubit<ChatConversationState> {
  final StudentChatRepository _repository;
  final ChatRealtimeService _realtime;
  final String conversationId;
  final String _myUserId;
  DateTime? _lastLoadedAt;

  static const Duration _ttl = Duration(seconds: 10);
  static const int _pageSize = 50;

  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<TypingEvent>? _typingSub;
  final Map<String, Timer> _typingTimers = {};

  ChatConversationCubit(
    this._repository,
    this.conversationId, {
    required ChatRealtimeService realtime,
    required String myUserId,
  })  : _realtime = realtime,
        _myUserId = myUserId,
        super(const ChatConversationState()) {
    _realtime.ensureConnected();
    _realtime.joinConversation(conversationId);
    _msgSub = _realtime.onMessage.listen(_onRealtimeMessage);
    _typingSub = _realtime.onTyping.listen(_onTyping);
  }

  Future<void> loadIfNeeded() async {
    if (state.status == ConversationStatus.loaded &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < _ttl) {
      return;
    }
    await loadMessages();
  }

  Future<void> loadMessages({bool showLoading = true}) async {
    if (showLoading) {
      emit(state.copyWith(status: ConversationStatus.loading));
    }
    try {
      final page = await _repository.fetchMessagePage(
        conversationId,
        limit: _pageSize,
      );
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: page.messages,
        hasMore: page.hasMore,
      ));
      _lastLoadedAt = DateTime.now();
      _markLatestRead();
    } catch (e) {
      if (showLoading) {
        emit(state.copyWith(
          status: ConversationStatus.error,
          errorMessage: 'Unable to load messages.',
        ));
      }
    }
  }

  /// Load an older page (messages before the earliest one currently shown).
  Future<void> loadOlder() async {
    if (state.isLoadingMore || !state.hasMore || state.messages.isEmpty) return;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final oldestId = state.messages.first.id;
      final page = await _repository.fetchMessagePage(
        conversationId,
        before: oldestId,
        limit: _pageSize,
      );
      // Drop any ids we already have, then prepend (page is oldest-first).
      final existingIds = state.messages.map((m) => m.id).toSet();
      final fresh =
          page.messages.where((m) => !existingIds.contains(m.id)).toList();
      emit(state.copyWith(
        messages: [...fresh, ...state.messages],
        hasMore: page.hasMore,
        isLoadingMore: false,
      ));
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  Future<void> sendMessage(
    String text, {
    MessageType type = MessageType.text,
  }) async {
    try {
      final sentMessage = await _repository.sendMessage(
        conversationId,
        text,
        type: type,
      );
      // Dedupe in case the realtime echo already appended it.
      if (state.messages.any((m) => m.id == sentMessage.id)) return;
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: [...state.messages, sentMessage],
      ));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to send message.'));
      rethrow;
    }
  }

  void notifyTyping(bool isTyping) =>
      _realtime.sendTyping(conversationId, isTyping);

  void _onRealtimeMessage(Map<String, dynamic> raw) {
    if ((raw['conversationId'] ?? '').toString() != conversationId) return;
    final msg = ChatMessageModel.fromBackend(raw, me: _myUserId);
    if (msg.id.isEmpty) return;

    final idx = state.messages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      // message:update (edit/reaction/delete) — replace in place.
      final updated = [...state.messages]..[idx] = msg;
      emit(state.copyWith(messages: updated));
      return;
    }
    emit(state.copyWith(
      status: ConversationStatus.loaded,
      messages: [...state.messages, msg],
    ));
    if (msg.senderId != _myUserId) _realtime.sendRead(conversationId, msg.id);
  }

  void _onTyping(TypingEvent e) {
    if (e.conversationId != conversationId || e.userId == _myUserId) return;
    final set = state.typingUserIds.toSet();
    _typingTimers.remove(e.userId)?.cancel();
    if (e.isTyping) {
      set.add(e.userId);
      // Auto-clear if we never receive the matching "stopped" event.
      _typingTimers[e.userId] = Timer(const Duration(seconds: 5), () {
        if (isClosed) return;
        emit(state.copyWith(
          typingUserIds:
              state.typingUserIds.where((id) => id != e.userId).toList(),
        ));
      });
    } else {
      set.remove(e.userId);
    }
    emit(state.copyWith(typingUserIds: set.toList()));
  }

  void _markLatestRead() {
    final incoming = state.messages.where((m) => m.senderId != _myUserId);
    if (incoming.isEmpty) return;
    _realtime.sendRead(conversationId, incoming.last.id);
  }

  @override
  Future<void> close() {
    _msgSub?.cancel();
    _typingSub?.cancel();
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    _realtime.leaveConversation(conversationId);
    return super.close();
  }
}
