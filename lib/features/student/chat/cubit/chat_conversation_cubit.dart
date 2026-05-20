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

  // No TTL - rely on cache-first loading with background refresh

  ChatConversationCubit(this._repository, this._socket, this.conversationId)
      : super(const ChatConversationState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == ConversationStatus.loaded && state.messages.isNotEmpty) {
      return;
    }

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
      if (state.members.isEmpty) {
        unawaited(loadMembers());
      }
      return;
    }

    await Future.wait([loadMessages(), loadMembers()]);
  }

  Future<void> loadMessages({bool showLoading = true}) async {
    // 1. Render from local cache instantly — no spinner if data exists.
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

    // 2. Background-refresh from network — updates silently if cache was shown.
    try {
      final networkMessages = await _repository.fetchMessages(conversationId, offset: 0, limit: 50);
      if (!isClosed) {
        // Merge network response with current state to avoid losing socket-arrived messages
        final mergedMap = <String, ChatMessageModel>{};
        
        // Add current state messages (including socket-arrived ones)
        for (final msg in state.messages) {
          mergedMap[msg.id] = msg;
        }
        
        // Add network messages (overwrites any with same ID)
        for (final msg in networkMessages) {
          mergedMap[msg.id] = msg;
        }
        
        // Convert to list and sort by timestamp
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
      // Suppress network error when cached data is already displayed.
      if (!isClosed && state.status != ConversationStatus.loaded) {
        emit(state.copyWith(
          status: ConversationStatus.error,
          errorMessage: 'Unable to load messages.',
        ));
      }
    }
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
      // Update existing message (edit or soft-delete from server).
      final updated = List<ChatMessageModel>.from(messages);
      updated[idx] = incoming;
      emit(state.copyWith(messages: updated));
      // Don't write to cache - let network refresh handle persistence
      return;
    }
    emit(state.copyWith(messages: [...messages, incoming]));
    // Don't write to cache - let network refresh handle persistence
    _socket.markRead(conversationId, incoming.id);
  }

  @override
  Future<void> close() {
    if (_socketJoined) {
      _socket.offMessage(conversationId, _onSocketMessage);
      _socket.leaveConversation(conversationId);
    }
    return super.close();
  }

  Future<void> loadMoreMessages() async {
    if (state.hasReachedMax || state.status == ConversationStatus.loading) return;

    try {
      final newMessages = await _repository.fetchMessages(
        conversationId,
        offset: state.messages.length,
        limit: 50,
      );
      
      emit(
        state.copyWith(
          status: ConversationStatus.loaded,
          messages: [...newMessages, ...state.messages], // new messages are older
          hasReachedMax: newMessages.length < 50,
        ),
      );
    } catch (_) {
      // Ignore errors on pagination to not break the UI
    }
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

  Future<void> _silentRefreshMessages() async {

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
      final messages = state.messages.where((m) => m.id != messageId).toList();
      emit(state.copyWith(messages: messages));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Failed to delete message'));
    }
  }
    try {
      final networkMessages = await _repository.fetchMessages(conversationId, offset: 0, limit: 50);
      if (!isClosed) {
        // Merge network response with current state to avoid losing socket-arrived messages
        final mergedMap = <String, ChatMessageModel>{};
        
        // Add current state messages (including socket-arrived ones)
        for (final msg in state.messages) {
          mergedMap[msg.id] = msg;
        }
        
        // Add network messages (overwrites any with same ID)
        for (final msg in networkMessages) {
          mergedMap[msg.id] = msg;
        }
        
        // Convert to list and sort by timestamp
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

  Future<void> sendMessage(String text) async {
    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
    final tempMessage = ChatMessageModel(
      id: tempId,
      senderId: 'temp', // Placeholder, will be replaced by real senderId from API
      senderName: 'You',
      content: text,
      timestamp: DateTime.now(),
      isRead: false,
      type: MessageType.text,
    );

    // Optimistic update - show immediately
    emit(state.copyWith(
      status: ConversationStatus.loaded,
      messages: [...state.messages, tempMessage],
    ));

    try {
      final sentMessage = await _repository.sendMessage(conversationId, text);
      
      // Check if socket already delivered the real message (race condition)
      final realAlreadyInState = state.messages.any((m) => m.id == sentMessage.id);
      
      if (realAlreadyInState) {
        // Socket beat us - just remove the temp message
        emit(state.copyWith(
          status: ConversationStatus.loaded,
          messages: state.messages.where((m) => m.id != tempId).toList(),
        ));
      } else {
        // Replace temp message with real message
        final updated = state.messages.map((m) {
          return m.id == tempId ? sentMessage : m;
        }).toList();
        emit(state.copyWith(
          status: ConversationStatus.loaded,
          messages: updated,
        ));
      }
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      // Remove temp message on error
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
      emit(
        state.copyWith(
          status: ConversationStatus.loaded,
          messages: [...state.messages, sentMessage],
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to send image.'));
      rethrow;
    }
  }

  Future<void> sendFileMessage(String filePath) async {
    try {
      final sentMessage = await _repository.sendFileMessage(conversationId, filePath);
      emit(
        state.copyWith(
          status: ConversationStatus.loaded,
          messages: [...state.messages, sentMessage],
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to send file.'));
      rethrow;
    }
  }
}
