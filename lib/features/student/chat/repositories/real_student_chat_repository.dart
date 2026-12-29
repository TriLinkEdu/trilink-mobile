import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/storage_service.dart';
import '../models/chat_models.dart';
import 'student_chat_repository.dart';

class RealStudentChatRepository implements StudentChatRepository {
  final ApiClient _api;
  final StorageService _storage;

  static const Duration _conversationsTtl = Duration(seconds: 20);
  static const Duration _messagesTtl = Duration(seconds: 10);

  static List<ChatConversationModel>? _conversationsCache;
  static DateTime? _conversationsFetchedAt;
  static Future<List<ChatConversationModel>>? _conversationsInFlight;

  static final Map<String, List<ChatMessageModel>> _messagesCache =
      <String, List<ChatMessageModel>>{};
  static final Map<String, DateTime> _messagesFetchedAt = <String, DateTime>{};
  static final Map<String, Future<List<ChatMessageModel>>> _messagesInFlight =
      <String, Future<List<ChatMessageModel>>>{};

  RealStudentChatRepository({
    ApiClient? apiClient,
    required StorageService storageService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService;

  /// Wipe all in-memory chat state. MUST be called on logout — the caches are
  /// static (process-global) and not scoped per user, so without this the next
  /// account signed in on the device would see the previous user's data.
  static void clearCaches() {
    _conversationsCache = null;
    _conversationsFetchedAt = null;
    _conversationsInFlight = null;
    _messagesCache.clear();
    _messagesFetchedAt.clear();
    _messagesInFlight.clear();
  }

  @override
  Future<List<ChatConversationModel>> fetchConversations() async {
    if (_conversationsCache != null && _conversationsFetchedAt != null) {
      final age = DateTime.now().difference(_conversationsFetchedAt!);
      if (age < _conversationsTtl) return _conversationsCache!;
    }

    final inFlight = _conversationsInFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchConversationsFresh();
    _conversationsInFlight = future;
    try {
      final data = await future;
      _conversationsCache = data;
      _conversationsFetchedAt = DateTime.now();
      return data;
    } finally {
      _conversationsInFlight = null;
    }
  }

  Future<List<ChatConversationModel>> _fetchConversationsFresh() async {
    // The list endpoint already returns lastMessageText / lastMessageAt /
    // lastMessageSenderName / unreadCount per conversation. Build everything
    // from that single response — no per-conversation "latest message" calls.
    final rows = await _api.getList(ApiConstants.conversations);
    final conversations = <ChatConversationModel>[];

    for (final raw in rows.whereType<Map<String, dynamic>>()) {
      final id = (raw['id'] ?? '').toString();
      if (id.isEmpty) continue;

      ChatMessageModel? lastMessage;
      final lastText = (raw['lastMessageText'] ?? '').toString();
      if (lastText.isNotEmpty) {
        lastMessage = ChatMessageModel(
          id: '',
          senderId: (raw['lastMessageSenderId'] ?? '').toString(),
          senderName: (raw['lastMessageSenderName'] ?? '').toString(),
          content: lastText,
          timestamp:
              DateTime.tryParse((raw['lastMessageAt'] ?? '').toString()) ??
              DateTime.now(),
          isRead: true,
        );
      }

      conversations.add(
        ChatConversationModel(
          id: id,
          title: (raw['title'] ?? 'Conversation').toString(),
          isGroup: (raw['type'] ?? 'group').toString() != 'direct',
          participantIds: const [],
          lastMessage: lastMessage,
          unreadCount: (raw['unreadCount'] as num?)?.toInt() ?? 0,
        ),
      );
    }

    return conversations;
  }

  @override
  Future<List<ChatMessageModel>> fetchMessages(String conversationId) async {
    final fetchedAt = _messagesFetchedAt[conversationId];
    final cached = _messagesCache[conversationId];
    if (cached != null && fetchedAt != null) {
      final age = DateTime.now().difference(fetchedAt);
      if (age < _messagesTtl) return cached;
    }

    final inFlight = _messagesInFlight[conversationId];
    if (inFlight != null) return inFlight;

    final future = _fetchMessagesFresh(conversationId);
    _messagesInFlight[conversationId] = future;
    try {
      final data = await future;
      _messagesCache[conversationId] = data;
      _messagesFetchedAt[conversationId] = DateTime.now();
      return data;
    } finally {
      _messagesInFlight.remove(conversationId);
    }
  }

  Future<List<ChatMessageModel>> _fetchMessagesFresh(
    String conversationId,
  ) async {
    final page = await fetchMessagePage(conversationId);
    return page.messages;
  }

  @override
  Future<MessagePage> fetchMessagePage(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    final me = _storage.currentUserId;
    // The messages endpoint is cursor-paginated and returns an envelope
    // { messages: [...], hasMore }, NOT a bare array — so it must be read with
    // get() and unwrapped. (Reading it as a list silently yielded [] before,
    // which is why no history ever showed.)
    final response = await _api.get(
      ApiConstants.conversationMessages(conversationId),
      queryParameters: {
        'limit': limit,
        if (before != null && before.isNotEmpty) 'before': before,
      },
    );

    final rows = (response['messages'] as List?) ?? const [];
    final messages = rows
        .whereType<Map<String, dynamic>>()
        .map((raw) => _mapMessage(raw, me))
        .toList();

    // Backend returns newest-first; show oldest-first.
    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return MessagePage(
      messages: messages,
      hasMore: response['hasMore'] == true,
    );
  }

  @override
  Future<ChatMessageModel> sendMessage(
    String conversationId,
    String content, {
    MessageType type = MessageType.text,
  }) async {
    final me = _storage.currentUserId;
    // API is text-only today; attachment type is carried in content labels
    // (e.g. "[Image] photo.jpg") and preserved locally on the returned model.
    final raw = await _api.post(
      ApiConstants.conversationMessages(conversationId),
      data: {'text': content},
    );
    final mapped = _mapMessage(raw, me);
    final sent = type == MessageType.text
        ? mapped
        : ChatMessageModel(
            id: mapped.id,
            senderId: mapped.senderId,
            senderName: mapped.senderName,
            content: mapped.content,
            timestamp: mapped.timestamp,
            isRead: mapped.isRead,
            type: type,
            readReceipts: mapped.readReceipts,
          );

    final existing = _messagesCache[conversationId] ?? const [];
    _messagesCache[conversationId] = [...existing, sent];
    _messagesFetchedAt[conversationId] = DateTime.now();
    // Force the conversation list to refresh its preview/unread on next read.
    _conversationsFetchedAt = null;

    return sent;
  }

  @override
  Future<ChatConversationModel> createConversation({
    required String title,
    required List<String> participantIds,
    required bool isGroup,
  }) async {
    final raw = await _api.post(
      ApiConstants.conversations,
      data: {
        'type': isGroup ? 'group' : 'direct',
        'title': title,
        'memberIds': participantIds,
        'parentVisible': false,
      },
    );

    _conversationsFetchedAt = null; // new conversation — invalidate list cache

    final id = (raw['id'] ?? '').toString();
    return ChatConversationModel(
      id: id,
      title: (raw['title'] ?? title).toString(),
      isGroup: (raw['type'] ?? 'group').toString() != 'direct',
      participantIds: participantIds,
      lastMessage: null,
      unreadCount: 0,
    );
  }

  @override
  Future<List<MessageReadReceipt>> fetchReadReceipts(String messageId) async {
    final rows = await _api.getList(
      ApiConstants.messageReadReceipts(messageId),
    );
    return rows.whereType<Map<String, dynamic>>().map((raw) {
      final readAt =
          DateTime.tryParse((raw['readAt'] ?? '').toString()) ?? DateTime.now();
      return MessageReadReceipt(
        messageId: (raw['messageId'] ?? messageId).toString(),
        userId: (raw['userId'] ?? '').toString(),
        readAt: readAt,
      );
    }).toList();
  }

  ChatMessageModel _mapMessage(Map<String, dynamic> raw, String me) =>
      ChatMessageModel.fromBackend(raw, me: me);

  @override
  Future<List<ChatContactModel>> searchUsers(String query) async {
    try {
      final rows = await _api.getList(
        ApiConstants.usersSearch,
        queryParameters: {'q': query},
      );
      return rows
          .whereType<Map<String, dynamic>>()
          .map((json) => ChatContactModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }
}
