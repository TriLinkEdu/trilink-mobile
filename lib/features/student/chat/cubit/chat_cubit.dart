import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/chat_socket_service.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import 'chat_state.dart';

export 'chat_state.dart';

class ChatCubit extends Cubit<ChatState> {
  final StudentChatRepository _repository;
  final ChatSocketService _socket;
  bool _socketSubscribed = false;
  DateTime? _lastLoadedAt;

  ChatCubit(this._repository, this._socket)
      : super(const ChatState(
          conversations: [],
          status: ChatStatus.initial,
        ));

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == ChatStatus.loaded && state.conversations.isNotEmpty) {
      return;
    }

    final cached = _repository.getCachedConversations();
    if (cached != null) {
      if (state.status != ChatStatus.loaded) {
        emit(state.copyWith(
          status: ChatStatus.loaded,
          conversations: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadConversations();
  }

  Future<void> loadConversations() async {

    // 2. Background-refresh from network — updates silently if cache was shown.
    try {
      final conversations = await _repository.fetchConversations();
      if (!isClosed) {
        emit(ChatState(status: ChatStatus.loaded, conversations: conversations));
        _lastLoadedAt = DateTime.now();
        _subscribeSocket();
      }
    } catch (e) {
      // Suppress network error when cached data is already displayed.
      if (!isClosed && state.status != ChatStatus.loaded) {
        emit(state.copyWith(
          status: ChatStatus.error,
          errorMessage: 'Unable to load conversations.',
        ));
      }
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final conversations = await _repository.fetchConversations();
      if (!isClosed) {
        emit(ChatState(status: ChatStatus.loaded, conversations: conversations));
        _lastLoadedAt = DateTime.now();
        _subscribeSocket();
      }
    } catch (_) {}
  }

  void _subscribeSocket() {
    if (_socketSubscribed) return;
    _socketSubscribed = true;
    _socket.onConversationUpdate(_onConversationUpdate);
  }

  void _onConversationUpdate(Map<String, dynamic> data) {
    if (isClosed) return;
    final convId = (data['conversationId'] ?? data['id'] ?? '').toString();
    if (convId.isEmpty) return;
    final unread = (data['unreadCount'] as num?)?.toInt();
    final lastText = (data['lastMessageText'] ?? '').toString();
    final lastAt = DateTime.tryParse((data['lastMessageAt'] ?? '').toString());

    // Write-through: persist the update so the next cold start shows fresh data.
    _repository.patchConversationInCache(
      convId,
      lastText: lastText.isNotEmpty ? lastText : null,
      lastAt: lastAt,
      unreadCount: unread,
    );

    final updated = state.conversations.map((c) {
      if (c.id != convId) return c;
      return c.copyWith(
        unreadCount: unread ?? c.unreadCount,
        lastMessage: lastAt != null
            ? c.lastMessage?.copyWith(content: lastText, timestamp: lastAt)
            : c.lastMessage,
      );
    }).toList();
    emit(state.copyWith(conversations: updated));
  }

  @override
  Future<void> close() {
    if (_socketSubscribed) {
      _socket.offConversationUpdate(_onConversationUpdate);
    }
    return super.close();
  }

  Future<ChatConversationModel?> createConversation({
    required String title,
    required List<String> participantIds,
    required bool isGroup,
  }) async {
    try {
      final conversation = await _repository.createConversation(
        title: title,
        participantIds: participantIds,
        isGroup: isGroup,
      );
      await loadConversations();
      return conversation;
    } catch (e) {
      emit(
        state.copyWith(
          status: ChatStatus.error,
          errorMessage: 'Unable to create conversation.',
        ),
      );
      return null;
    }
  }

  /// Optimistically zero the unread badge when the user taps a conversation,
  /// before the server round-trip confirms it.
  void clearUnread(String conversationId) {
    final updated = state.conversations
        .map((c) => c.id == conversationId ? c.copyWith(unreadCount: 0) : c)
        .toList();
    emit(state.copyWith(conversations: updated));
  }
}
