import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/socket_service.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import 'chat_conversation_state.dart';

export 'chat_conversation_state.dart';

class ChatConversationCubit extends Cubit<ChatConversationState> {
  final StudentChatRepository _repository;
  final SocketService? _socket;
  final String conversationId;
  final String? _currentUserId;
  DateTime? _lastLoadedAt;
  Timer? _typingDebounceTimer;
  StreamSubscription? _messageSub;
  StreamSubscription? _typingSub;

  static const Duration _ttl = Duration(seconds: 10);
  static const Duration _typingDebounce = Duration(milliseconds: 1500);

  ChatConversationCubit(
    this._repository,
    this.conversationId, {
    SocketService? socketService,
    String? currentUserId,
  })  : _socket = socketService,
        _currentUserId = currentUserId,
        super(ChatConversationState(
          messages: _repository.getCachedMessages(conversationId) ?? const [],
          status: _repository.getCachedMessages(conversationId) != null 
              ? ConversationStatus.loaded 
              : ConversationStatus.initial,
          isSocketConnected: socketService?.isConnected ?? false,
        )) {
    _subscribeSocket();
  }

  void _subscribeSocket() {
    final socket = _socket;
    if (socket == null) return;

    // Ensure socket is connected and join conversation
    socket.connect();
    emit(state.copyWith(isSocketConnected: socket.isConnected));
    socket.joinConversation(conversationId);

    // Listen to message stream
    _messageSub = socket.messageNewStream.listen((data) {
      _handleNewMessageData(data);
    });

    // Listen to typing stream
    _typingSub = socket.typingUpdateStream.listen((data) {
      _handleTypingData(data);
    });
  }

  /// Handle new message from socket (raw data)
  void _handleNewMessageData(Map<String, dynamic> data) {
    final msgConvId = data['conversationId'] as String?;
    if (msgConvId != conversationId) return;

    final senderId = data['senderId'] as String? ?? 
                    data['sender']?['id'] as String?;
    if (senderId == _currentUserId) return; // Skip own messages

    // Check if already exists
    final messageId = data['id'] as String?;
    if (messageId != null && state.messages.any((m) => m.id == messageId)) {
      return;
    }

    // Parse message and add to state
    final message = _parseMessage(data);
    if (message != null) {
      emit(state.copyWith(messages: [...state.messages, message]));
      markLastRead();
    }
  }

  ChatMessageModel? _parseMessage(Map<String, dynamic> raw) {
    try {
      final sender = raw['sender'] as Map<String, dynamic>?;
      final senderId = sender?['id'] as String? ?? raw['senderId'] as String? ?? '';
      final createdAt = DateTime.tryParse((raw['createdAt'] ?? '').toString()) ?? DateTime.now();
      
      return ChatMessageModel(
        id: raw['id'] as String? ?? '',
        senderId: senderId,
        senderName: sender?['name'] as String? ?? raw['senderName'] as String? ?? 'Unknown',
        content: raw['text'] as String? ?? raw['content'] as String? ?? '',
        timestamp: createdAt,
        isRead: senderId == _currentUserId,
        type: _mapMessageType(raw['type'] as String?, raw['mediaType'] as String?),
        mediaFileId: raw['mediaFileId'] as String?,
        mediaUrl: raw['media']?['url'] as String?,
        mediaType: raw['mediaType'] as String?,
      );
    } catch (e) {
      return null;
    }
  }

  MessageType _mapMessageType(String? type, String? mediaType) {
    if (type == 'image' || mediaType == 'image') return MessageType.image;
    if (type == 'file' || mediaType == 'file') return MessageType.file;
    if (type == 'system') return MessageType.system;
    return MessageType.text;
  }

  /// Handle typing indicator from socket (raw data)
  void _handleTypingData(Map<String, dynamic> data) {
    final convId = data['conversationId'] as String?;
    if (convId != conversationId) return;

    final userId = data['userId'] as String?;
    if (userId == null || userId == _currentUserId) return;

    final isTyping = data['isTyping'] as bool? ?? false;
    final currentTyping = Set<String>.from(state.typingUsers);
    
    if (isTyping) {
      currentTyping.add(userId);
    } else {
      currentTyping.remove(userId);
    }
    emit(state.copyWith(typingUsers: currentTyping));
  }

  /// Send typing indicator with debounce
  void onTyping() {
    _typingDebounceTimer?.cancel();
    _socket?.sendTyping(conversationId, true);

    // Auto-stop typing after debounce period
    _typingDebounceTimer = Timer(_typingDebounce, () {
      stopTyping();
    });
  }

  /// Stop typing indicator
  void stopTyping() {
    _typingDebounceTimer?.cancel();
    _socket?.sendTyping(conversationId, false);
  }

  @override
  Future<void> close() {
    _typingDebounceTimer?.cancel();
    stopTyping();
    _messageSub?.cancel();
    _typingSub?.cancel();
    _socket?.leaveConversation(conversationId);
    return super.close();
  }

  void markLastRead() {
    final last = state.messages.isNotEmpty ? state.messages.last : null;
    if (last == null || last.id.isEmpty) return;
    _socket?.sendReadUpdate(conversationId, last.id);
    _repository.markRead(conversationId, last.id);
  }

  Future<void> loadIfNeeded() async {
    if (state.status == ConversationStatus.loaded &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < _ttl) {
      return;
    }
    await Future.wait([loadMessages(), loadMembers()]);
  }

  Future<void> loadMessages({bool showLoading = true}) async {
    if (showLoading && state.messages.isEmpty) {
      emit(state.copyWith(status: ConversationStatus.loading));
    }
    try {
      final messages = await _repository.fetchMessages(conversationId, limit: 50);
      emit(
        ChatConversationState(
          status: ConversationStatus.loaded,
          messages: messages,
          hasReachedMax: messages.length < 50,
        ),
      );
      _lastLoadedAt = DateTime.now();
      markLastRead();
    } catch (e) {
      if (showLoading) {
        emit(
          state.copyWith(
            status: ConversationStatus.error,
            errorMessage: 'Unable to load messages.',
          ),
        );
      }
    }
  }

  Future<void> loadMoreMessages() async {
    if (state.hasReachedMax || state.status == ConversationStatus.loading) return;

    // Use oldest held message ID as cursor for the backend's before-based pagination.
    final oldestId = state.messages.isNotEmpty ? state.messages.first.id : null;
    if (oldestId == null || oldestId.isEmpty) return;

    try {
      final newMessages = await _repository.fetchMessages(
        conversationId,
        before: oldestId,
        limit: 50,
      );

      emit(
        state.copyWith(
          status: ConversationStatus.loaded,
          messages: [...newMessages, ...state.messages],
          hasReachedMax: newMessages.length < 50,
        ),
      );
    } catch (_) {
      // Ignore pagination errors to keep existing messages visible.
    }
  }

  void injectMessage(ChatMessageModel message) {
    final already = state.messages.any((m) => m.id == message.id);
    if (already) return;
    emit(
      state.copyWith(
        status: ConversationStatus.loaded,
        messages: [...state.messages, message],
      ),
    );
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

  Future<void> sendMessage(String text) async {
    // 1. Create a temporary pending message shown immediately
    final tempId = 'pending_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = ChatMessageModel(
      id: tempId,
      senderId: _currentUserId ?? '',
      senderName: 'You',
      content: text,
      timestamp: DateTime.now(),
      isRead: true,
      isPending: true,
    );
    emit(state.copyWith(messages: [...state.messages, optimistic]));

    try {
      final sentMessage = await _repository.sendMessage(conversationId, text);
      // 2. Replace the pending bubble with the real confirmed message
      final updated = state.messages
          .where((m) => m.id != tempId)
          .toList()
        ..add(sentMessage);
      emit(state.copyWith(status: ConversationStatus.loaded, messages: updated));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      // 3. Mark the bubble as failed so user sees a retry option
      final failed = state.messages.map((m) {
        if (m.id == tempId) {
          return ChatMessageModel(
            id: tempId,
            senderId: m.senderId,
            senderName: m.senderName,
            content: m.content,
            timestamp: m.timestamp,
            isRead: m.isRead,
            isPending: false,
            isFailed: true,
          );
        }
        return m;
      }).toList();
      emit(state.copyWith(messages: failed));
      rethrow;
    }
  }

  Future<void> retrySendMessage(String tempId, String text) async {
    // Remove the failed message and resend
    final without = state.messages.where((m) => m.id != tempId).toList();
    emit(state.copyWith(messages: without));
    await sendMessage(text);
  }

  Future<void> sendImageMessage(String imagePath) async {
    final tempId = 'pending_img_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = ChatMessageModel(
      id: tempId,
      senderId: _currentUserId ?? '',
      senderName: 'You',
      content: '',
      timestamp: DateTime.now(),
      isRead: true,
      type: MessageType.image,
      isPending: true,
    );
    emit(state.copyWith(messages: [...state.messages, optimistic]));

    try {
      final sentMessage = await _repository.sendImageMessage(conversationId, imagePath);
      final updated = state.messages
          .where((m) => m.id != tempId)
          .toList()
        ..add(sentMessage);
      emit(state.copyWith(status: ConversationStatus.loaded, messages: updated));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      final failed = state.messages.map((m) {
        if (m.id == tempId) {
          return ChatMessageModel(
            id: tempId,
            senderId: m.senderId,
            senderName: m.senderName,
            content: '[Image failed to send]',
            timestamp: m.timestamp,
            isRead: m.isRead,
            isPending: false,
            isFailed: true,
          );
        }
        return m;
      }).toList();
      emit(state.copyWith(messages: failed));
      rethrow;
    }
  }

  Future<void> sendFileMessage(String filePath) async {
    final tempId = 'pending_file_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = ChatMessageModel(
      id: tempId,
      senderId: _currentUserId ?? '',
      senderName: 'You',
      content: '',
      timestamp: DateTime.now(),
      isRead: true,
      type: MessageType.file,
      isPending: true,
    );
    emit(state.copyWith(messages: [...state.messages, optimistic]));

    try {
      final sentMessage = await _repository.sendFileMessage(conversationId, filePath);
      final updated = state.messages
          .where((m) => m.id != tempId)
          .toList()
        ..add(sentMessage);
      emit(state.copyWith(status: ConversationStatus.loaded, messages: updated));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      final failed = state.messages.map((m) {
        if (m.id == tempId) {
          return ChatMessageModel(
            id: tempId,
            senderId: m.senderId,
            senderName: m.senderName,
            content: '[File failed to send]',
            timestamp: m.timestamp,
            isRead: m.isRead,
            isPending: false,
            isFailed: true,
          );
        }
        return m;
      }).toList();
      emit(state.copyWith(messages: failed));
      rethrow;
    }
  }
}
