import 'dart:async';

import '../constants/api_constants.dart';
import '../services/socket_service.dart';
import '../services/storage_service.dart';
import '../../features/student/chat/models/chat_models.dart';

typedef MessageHandler = void Function(ChatMessageModel message);
typedef ConversationUpdateHandler = void Function(Map<String, dynamic> raw);
typedef TypingHandler = void Function(String conversationId, String userId, bool isTyping);

class ChatSocketService {
  final StorageService _storage;

  StreamSubscription? _messageNewSub;
  StreamSubscription? _messageUpdateSub;
  StreamSubscription? _convUpdateSub;
  StreamSubscription? _typingSub;

  final Map<String, Set<MessageHandler>> _messageListeners = {};
  final Set<ConversationUpdateHandler> _convUpdateListeners = {};
  final Set<TypingHandler> _typingListeners = {};

  String _currentUserId = '';

  ChatSocketService({required StorageService storageService})
      : _storage = storageService;

  bool get isConnected => SocketService().isConnected;

  // ── Connect / Disconnect ────────────────────────────────────

  Future<void> connect() async {
    if (_messageNewSub != null) return;

    final user = await _storage.getUser();
    _currentUserId = (user?['id'] ?? '').toString();

    _messageNewSub = SocketService().messageNewStream.listen(_handleMessageNew);
    _messageUpdateSub = SocketService().messageUpdateStream.listen(_handleMessageNew);
    _convUpdateSub = SocketService().conversationUpdateStream.listen(_handleConversationUpdate);
    _typingSub = SocketService().typingUpdateStream.listen(_handleTyping);
  }

  void disconnect() {
    _messageNewSub?.cancel();
    _messageUpdateSub?.cancel();
    _convUpdateSub?.cancel();
    _typingSub?.cancel();
    _messageNewSub = null;
    _messageUpdateSub = null;
    _convUpdateSub = null;
    _typingSub = null;
    _messageListeners.clear();
    _convUpdateListeners.clear();
    _typingListeners.clear();
  }

  // ── Room management ─────────────────────────────────────────

  void joinConversation(String conversationId) {
    SocketService().joinConversation(conversationId);
  }

  void leaveConversation(String conversationId) {
    SocketService().leaveConversation(conversationId);
  }

  // ── Outgoing events ─────────────────────────────────────────

  void sendTyping(String conversationId, {required bool isTyping}) {
    SocketService().sendTyping(conversationId, isTyping);
  }

  void markRead(String conversationId, String messageId) {
    SocketService().sendReadUpdate(conversationId, messageId);
  }

  // ── Subscriptions ───────────────────────────────────────────

  void onMessage(String conversationId, MessageHandler handler) {
    _messageListeners.putIfAbsent(conversationId, () => {}).add(handler);
  }

  void offMessage(String conversationId, MessageHandler handler) {
    _messageListeners[conversationId]?.remove(handler);
  }

  void onConversationUpdate(ConversationUpdateHandler handler) {
    _convUpdateListeners.add(handler);
  }

  void offConversationUpdate(ConversationUpdateHandler handler) {
    _convUpdateListeners.remove(handler);
  }

  void onTyping(TypingHandler handler) {
    _typingListeners.add(handler);
  }

  void offTyping(TypingHandler handler) {
    _typingListeners.remove(handler);
  }

  // ── Internal event handlers ─────────────────────────────────

  void _handleMessageNew(Map<String, dynamic> data) {
    final conversationId = (data['conversationId'] ?? '').toString();
    final listeners = _messageListeners[conversationId];
    if (listeners == null || listeners.isEmpty) return;

    try {
      final message = _mapMessage(data);
      for (final handler in List.of(listeners)) {
        handler(message);
      }
    } catch (_) {
      // Malformed payload — ignore.
    }
  }

  void _handleConversationUpdate(Map<String, dynamic> data) {
    for (final handler in List.of(_convUpdateListeners)) {
      handler(data);
    }
  }

  void _handleTyping(Map<String, dynamic> data) {
    final conversationId = (data['conversationId'] ?? '').toString();
    final userId = (data['userId'] ?? '').toString();
    final isTyping = data['isTyping'] == true;
    for (final handler in List.of(_typingListeners)) {
      handler(conversationId, userId, isTyping);
    }
  }

  // ── Message mapping ─────────────────────────────────────────

  ChatMessageModel _mapMessage(Map<String, dynamic> raw) {
    final senderId = (raw['senderId'] ?? '').toString();
    final senderName = (raw['senderName'] ?? '').toString();
    final mediaFileId = (raw['mediaFileId'] ?? '').toString();
    final mediaType = (raw['mediaType'] ?? '').toString();
    final createdAt =
        DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
        DateTime.now();

    MessageType type = MessageType.text;
    if (mediaType == 'image') type = MessageType.image;
    if (mediaType == 'video' || mediaType == 'audio' || mediaType == 'file') {
      type = MessageType.file;
    }

    final mediaUrl = mediaFileId.isEmpty
        ? null
        : '${ApiConstants.fileBaseUrl}${ApiConstants.fileDownload(mediaFileId)}';

    return ChatMessageModel(
      id: (raw['id'] ?? '').toString(),
      senderId: senderId,
      senderName:
          senderId == _currentUserId ? 'You' : (senderName.isEmpty ? 'User' : senderName),
      content: (raw['text'] ?? '').toString(),
      timestamp: createdAt,
      isRead: senderId == _currentUserId,
      type: type,
      senderProfileImage: (raw['senderProfileImage'] ?? '').toString().isEmpty
          ? null
          : (raw['senderProfileImage'] as String),
      senderRole: (raw['senderRole'] ?? '').toString().isEmpty
          ? null
          : (raw['senderRole'] as String),
      senderGrade: (raw['senderGrade'] ?? '').toString().isEmpty
          ? null
          : (raw['senderGrade'] as String),
      mediaFileId: mediaFileId.isEmpty ? null : mediaFileId,
      mediaUrl: mediaUrl,
      mediaType: mediaType.isEmpty ? null : mediaType,
      mediaName: (raw['mediaName'] ?? '').toString().isEmpty
          ? null
          : (raw['mediaName'] as String),
      mediaMimeType: (raw['mediaMimeType'] ?? '').toString().isEmpty
          ? null
          : (raw['mediaMimeType'] as String),
      readReceipts: const [],
    );
  }
}
