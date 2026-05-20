import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/chat_socket_service.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import 'chat_conversation_state.dart';

export 'chat_conversation_state.dart';

class ChatConversationCubit extends Cubit<ChatConversationState> {
  final StudentChatRepository _repository;
  final ChatSocketService _socket;
  final String conversationId;
  DateTime? _lastLoadedAt;
  bool _socketJoined = false;

  ChatConversationCubit(this._repository, this._socket, this.conversationId)
      : super(const ChatConversationState());

  Future<void> loadIfNeeded() async {
    if (state.status == ConversationStatus.loaded && state.messages.isNotEmpty) return;

    final cached = _repository.getCachedMessages(conversationId);
    if (cached != null && cached.isNotEmpty) {
      if (state.status != ConversationStatus.loaded) {
        emit(ChatConversationState(
          status: ConversationStatus.loaded,
          messages: cached,
          members: state.members,
          hasReachedMax: cached.length < 50,
        ));
        _lastLoadedAt = DateTime.now();
        _joinSocket();
        _socket.markRead(conversationId, cached.last.id);
      }
      _silentRefreshMessages();
      if (state.members.isEmpty) unawaited(loadMembers());
      return;
    }

    await Future.wait([loadMessages(), loadMembers()]);
  }

  Future<void> loadMessages({bool showLoading = true}) async {
    final cached = _repository.getCachedMessages(conversationId);
    if (cached != null && cached.isNotEmpty) {
      emit(ChatConversationState(
        status: ConversationStatus.loaded,
        messages: cached,
        members: state.members,
        hasReachedMax: cached.length < 50,
      ));
      _lastLoadedAt = DateTime.now();
      _joinSocket();
      _socket.markRead(conversationId, cached.last.id);
    } else if (showLoading) {
      emit(state.copyWith(status: ConversationStatus.loading));
    }

    try {
      final networkMessages = await _repository.fetchMessages(conversationId, offset: 0, limit: 50);
      if (!isClosed) {
        final mergedMap = <String, ChatMessageModel>{};
        for (final msg in state.messages) mergedMap[msg.id] = msg;
        for (final msg in networkMessages) mergedMap[msg.id] = msg;
        final merged = mergedMap.values.toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        emit(ChatConversationState(
          status: ConversationStatus.loaded,
          messages: merged,
          members: state.members,
          hasReachedMax: merged.length < 50,
        ));
        _lastLoadedAt = DateTime.now();
        _joinSocket();
        if (merged.isNotEmpty) _socket.markRead(conversationId, merged.last.id);
      }
    } catch (e) {
      if (!isClosed && state.status != ConversationStatus.loaded) {
        emit(state.copyWith(status: ConversationStatus.error, errorMessage: 'Unable to load messages.'));
      }
    }
  }

  Future<void> loadMoreMessages() async {
    if (state.hasReachedMax || state.status == ConversationStatus.loading) return;
    try {
      final newMessages = await _repository.fetchMessages(
        conversationId,
        offset: state.messages.length,
        limit: 50,
      );
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: [...newMessages, ...state.messages],
        hasReachedMax: newMessages.length < 50,
      ));
    } catch (_) {}
  }

  Future<void> loadMembers() async {
    if (state.membersLoading) return;
    emit(state.copyWith(membersLoading: true));
    try {
      final members = await _repository.fetchConversationMembers(conversationId);
      emit(state.copyWith(members: members, membersLoading: false));
    } catch (e) {
      emit(state.copyWith(membersLoading: false));
    }
  }

  Future<void> sendMessage(String text, {String? replyToId}) async {
    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
    final tempMessage = ChatMessageModel(
      id: tempId,
      senderId: 'temp',
      senderName: 'You',
      content: text,
      timestamp: DateTime.now(),
      isRead: false,
      type: MessageType.text,
    );

    emit(state.copyWith(
      status: ConversationStatus.loaded,
      messages: [...state.messages, tempMessage],
    ));

    try {
      final sentMessage = await _repository.sendMessage(conversationId, text, replyToId: replyToId);
      final realAlreadyInState = state.messages.any((m) => m.id == sentMessage.id);
      if (realAlreadyInState) {
        emit(state.copyWith(messages: state.messages.where((m) => m.id != tempId).toList()));
      } else {
        emit(state.copyWith(
          status: ConversationStatus.loaded,
          messages: state.messages.map((m) => m.id == tempId ? sentMessage : m).toList(),
        ));
      }
      _lastLoadedAt = DateTime.now();
      if (replyToId != null) emit(state.copyWith(replyingTo: null));
    } catch (e) {
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: state.messages.where((m) => m.id != tempId).toList(),
        errorMessage: 'Unable to send message.',
      ));
      rethrow;
    }
  }

  Future<void> sendImageMessage(String imagePath) async {
    try {
      final sentMessage = await _repository.sendImageMessage(conversationId, imagePath);
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: [...state.messages, sentMessage],
      ));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to send image.'));
      rethrow;
    }
  }

  Future<void> sendFileMessage(String filePath) async {
    try {
      final sentMessage = await _repository.sendFileMessage(conversationId, filePath);
      emit(state.copyWith(
        status: ConversationStatus.loaded,
        messages: [...state.messages, sentMessage],
      ));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to send file.'));
      rethrow;
    }
  }

  Future<void> editMessage(String messageId, String newContent) async {
    try {
      final updated = await _repository.editMessage(conversationId, messageId, newContent);
      final messages = List<ChatMessageModel>.from(state.messages);
      final idx = messages.indexWhere((m) => m.id == messageId);
      if (idx >= 0) {
        messages[idx] = updated;
        emit(state.copyWith(messages: messages));
      }
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Failed to edit message'));
    }
  }

  Future<void> deleteMessage(String messageId) async {
    try {
      await _repository.deleteMessage(conversationId, messageId);
      emit(state.copyWith(messages: state.messages.where((m) => m.id != messageId).toList()));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Failed to delete message'));
    }
  }

  Future<void> toggleReaction(String messageId, String emoji) async {
    if (state.status != ConversationStatus.loaded) return;
    try {
      await _repository.toggleReaction(conversationId, messageId, emoji);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Failed to add reaction'));
    }
  }

  void setReplyingTo(ChatMessageModel? message) => emit(state.copyWith(replyingTo: message));

  void cancelReply() => emit(state.copyWith(replyingTo: null));

  void setSearchQuery(String query) => emit(state.copyWith(searchQuery: query));

  void clearSearch() => emit(state.copyWith(searchQuery: ''));

  List<ChatMessageModel> get filteredMessages {
    if (state.searchQuery.isEmpty) return state.messages;
    final query = state.searchQuery.toLowerCase();
    return state.messages.where((m) => 
      m.content.toLowerCase().contains(query) ||
      m.senderName.toLowerCase().contains(query)
    ).toList();
  }

  void _joinSocket() {
    if (_socketJoined) return;
    _socketJoined = true;
    _socket.joinConversation(conversationId);
    _socket.onMessage(conversationId, _onSocketMessage);
  }

  void _onSocketMessage(ChatMessageModel incoming) {
    if (isClosed) return;
    final messages = state.messages;
    final idx = messages.indexWhere((m) => m.id == incoming.id);
    if (idx >= 0) {
      // Update existing message (e.g., reactions, edits)
      final updated = List<ChatMessageModel>.from(messages);
      updated[idx] = incoming;
      emit(state.copyWith(messages: updated));
      _repository.updateMessageInCache(conversationId, incoming);
      return;
    }
    // New message
    emit(state.copyWith(messages: [...messages, incoming]));
    _repository.appendMessageToCache(conversationId, incoming);
    _socket.markRead(conversationId, incoming.id);
  }

  Future<void> _silentRefreshMessages() async {
    try {
      final networkMessages = await _repository.fetchMessages(conversationId, offset: 0, limit: 50);
      if (!isClosed) {
        final mergedMap = <String, ChatMessageModel>{};
        for (final msg in state.messages) mergedMap[msg.id] = msg;
        for (final msg in networkMessages) mergedMap[msg.id] = msg;
        final merged = mergedMap.values.toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        emit(ChatConversationState(
          status: ConversationStatus.loaded,
          messages: merged,
          members: state.members,
          hasReachedMax: merged.length < 50,
        ));
        _lastLoadedAt = DateTime.now();
        _joinSocket();
        if (merged.isNotEmpty) _socket.markRead(conversationId, merged.last.id);
      }
    } catch (_) {}
  }

  @override
  Future<void> close() {
    if (_socketJoined) {
      _socket.offMessage(conversationId, _onSocketMessage);
      _socket.leaveConversation(conversationId);
    }
    return super.close();
  }
}
