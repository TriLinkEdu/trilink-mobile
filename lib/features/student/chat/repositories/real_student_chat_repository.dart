import 'dart:async';
import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/local_cache_service.dart';
import '../../../../core/services/socket_service.dart';
import '../../../../core/services/storage_service.dart';
import '../models/chat_models.dart';
import 'student_chat_repository.dart';

class RealStudentChatRepository implements StudentChatRepository {
  final ApiClient _api;
  final StorageService _storage;
  final LocalCacheService _cacheService;
  final SocketService _socket;

  static const Duration _conversationsTtl = Duration(seconds: 20);
  static const Duration _messagesTtl = Duration(seconds: 10);

  List<ChatConversationModel>? _conversationsCache;
  DateTime? _conversationsFetchedAt;
  Future<List<ChatConversationModel>>? _conversationsInFlight;

  final Map<String, List<ChatMessageModel>> _messagesCache =
      <String, List<ChatMessageModel>>{};
  final Map<String, DateTime> _messagesFetchedAt = <String, DateTime>{};
  final Map<String, Future<List<ChatMessageModel>>> _messagesInFlight =
      <String, Future<List<ChatMessageModel>>>{};

  // ── Socket State ────────────────────────────────────────────
  String? _currentConversationId;
  bool _socketHandlersRegistered = false;

  @override
  void clearCache() {
    _conversationsCache = null;
    _conversationsFetchedAt = null;
    _conversationsInFlight = null;
    _messagesCache.clear();
    _messagesFetchedAt.clear();
    _messagesInFlight.clear();
  }

  @override
  List<ChatConversationModel>? getCachedConversations() => _conversationsCache;

  @override
  List<ChatMessageModel>? getCachedMessages(String conversationId) =>
      _messagesCache[conversationId];

  RealStudentChatRepository({
    ApiClient? apiClient,
    required StorageService storageService,
    required LocalCacheService cacheService,
    SocketService? socketService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService,
       _cacheService = cacheService,
       _socket = socketService ?? SocketService() {
    _initSocketListeners();
  }

  /// Initialize socket event listeners for real-time updates
  void _initSocketListeners() {
    if (_socketHandlersRegistered) return;
    _socketHandlersRegistered = true;

    // Listen to SocketService streams (which uses singleton)
    _socket.messageNewStream.listen(_handleSocketNewMessage);
    _socket.conversationUpdateStream.listen(_handleConversationUpdate);
    _socket.typingUpdateStream.listen(_handleSocketTyping);
    _socket.presenceUpdateStream.listen(_handlePresenceUpdate);
    _socket.readUpdateStream.listen(_handleReadUpdate);
  }

  /// Handle new message from socket
  void _handleSocketNewMessage(Map<String, dynamic> data) {
    final conversationId = data['conversationId'] as String?;
    if (conversationId == null) return;

    // Only process if we have this conversation cached
    final cached = _messagesCache[conversationId];
    if (cached == null) return;

    // Check if message already exists
    final messageId = data['id'] as String?;
    if (messageId != null && cached.any((m) => m.id == messageId)) {
      return; // Already have this message
    }

    // Parse and add the new message
    final message = _mapMessageFromSocket(data);
    if (message != null) {
      _messagesCache[conversationId] = [...cached, message];
      _messagesFetchedAt[conversationId] = DateTime.now();
      _conversationsFetchedAt = null; // Invalidate conversation list
    }
  }

  ChatMessageModel? _mapMessageFromSocket(Map<String, dynamic> raw) {
    try {
      final sender = raw['sender'] as Map<String, dynamic>?;
      return ChatMessageModel(
        id: raw['id'] as String? ?? '',
        senderId: sender?['id'] as String? ?? raw['senderId'] as String? ?? '',
        senderName: sender?['name'] as String? ?? raw['senderName'] as String? ?? 'Unknown',
        content: raw['text'] as String? ?? raw['content'] as String? ?? '',
        timestamp: _parseDate(raw['createdAt'] ?? raw['timestamp']),
        isRead: raw['isRead'] as bool? ?? false,
        type: _mapMessageType(raw['type'] as String?),
        mediaUrl: raw['media']?['url'] as String?,
        mediaType: raw['media']?['mimeType'] as String?,
        mediaFileId: raw['mediaFileId'] as String?,
        replyToId: raw['replyToId'] as String?,
        replyToText: raw['replyTo']?['text'] as String?,
      );
    } catch (e) {
      return null;
    }
  }

  DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }

  MessageType _mapMessageType(String? type) {
    switch (type) {
      case 'image':
        return MessageType.image;
      case 'file':
        return MessageType.file;
      case 'system':
        return MessageType.system;
      default:
        return MessageType.text;
    }
  }

  /// Handle conversation update from socket (title, participants, block status, etc)
  void _handleConversationUpdate(Map<String, dynamic> data) {
    final conversationId = data['id'] as String? ?? data['conversationId'] as String?;
    if (conversationId == null) return;

    // Check if this is a block/unblock update
    final blockedByMe = data['blockedByMe'] as bool?;
    final blockedMe = data['blockedMe'] as bool?;

    // Update cached conversation if it exists
    if (_conversationsCache != null) {
      final index = _conversationsCache!.indexWhere((c) => c.id == conversationId);
      if (index != -1) {
        final conv = _conversationsCache![index];
        _conversationsCache![index] = ChatConversationModel(
          id: conv.id,
          title: data['title'] as String? ?? conv.title,
          isGroup: data['isGroup'] as bool? ?? conv.isGroup,
          participantIds: conv.participantIds,
          lastMessage: conv.lastMessage,
          unreadCount: data['unreadCount'] as int? ?? conv.unreadCount,
          avatarPath: data['avatarPath'] as String? ?? conv.avatarPath,
          blockedByMe: blockedByMe ?? conv.blockedByMe,
          blockedMe: blockedMe ?? conv.blockedMe,
        );
      }
    }

    // Invalidate conversation cache timestamp to force UI refresh
    _conversationsFetchedAt = null;
  }

  /// Handle typing indicator from socket
  void _handleSocketTyping(Map<String, dynamic> data) {
    // Typing updates are handled by the UI layer listening directly to socket
    // This handler is here for any repository-level processing if needed
  }

  /// Handle presence/online status updates
  void _handlePresenceUpdate(Map<String, dynamic> data) {
    // Presence updates handled by UI layer
  }

  /// Handle read receipts
  void _handleReadUpdate(Map<String, dynamic> data) {
    final messageId = data['messageId'] as String?;
    if (messageId == null) return;

    // Find and update message read status in all caches
    for (final entry in _messagesCache.entries) {
      final messages = entry.value;
      final index = messages.indexWhere((m) => m.id == messageId);
      if (index != -1) {
        final updated = ChatMessageModel(
          id: messages[index].id,
          senderId: messages[index].senderId,
          senderName: messages[index].senderName,
          content: messages[index].content,
          timestamp: messages[index].timestamp,
          isRead: true,
          type: messages[index].type,
          mediaUrl: messages[index].mediaUrl,
          mediaType: messages[index].mediaType,
          mediaFileId: messages[index].mediaFileId,
          mediaName: messages[index].mediaName,
          mediaMimeType: messages[index].mediaMimeType,
          mediaSize: messages[index].mediaSize,
          readReceipts: messages[index].readReceipts,
          senderProfileImage: messages[index].senderProfileImage,
          senderRole: messages[index].senderRole,
          senderGrade: messages[index].senderGrade,
          replyToId: messages[index].replyToId,
          replyToText: messages[index].replyToText,
          isPending: messages[index].isPending,
          isFailed: messages[index].isFailed,
        );
        _messagesCache[entry.key] = [
          ...messages.sublist(0, index),
          updated,
          ...messages.sublist(index + 1),
        ];
        break;
      }
    }
  }

  /// Join a conversation room via socket
  void joinConversation(String conversationId) {
    _currentConversationId = conversationId;
    _socket.joinConversation(conversationId);
  }

  /// Leave a conversation room via socket
  void leaveConversation(String conversationId) {
    if (_currentConversationId == conversationId) {
      _currentConversationId = null;
    }
    _socket.leaveConversation(conversationId);
  }

  /// Start typing indicator
  void startTyping(String conversationId) {
    _socket.sendTyping(conversationId, true);
  }

  /// Stop typing indicator
  void stopTyping(String conversationId) {
    _socket.sendTyping(conversationId, false);
  }

  /// Mark message as read
  void markAsRead(String conversationId, String messageId) {
    _socket.sendReadUpdate(conversationId, messageId);
  }

  /// Expose socket service for UI to listen to typing and other events
  SocketService get socket => _socket;

  /// Dispose socket handlers
  void dispose() {
    if (_currentConversationId != null) {
      _socket.leaveConversation(_currentConversationId!);
    }
  }

  // ── Cache keys ─────────────────────────────────────────────

  static String _conversationsCacheKey(String userId) =>
      'chat_conversations_v1_$userId';
  static String _messagesCacheKey(String conversationId) =>
      'chat_messages_v1_$conversationId';

  // ── Conversations ───────────────────────────────────────────

  @override
  Future<List<ChatConversationModel>> fetchConversations() async {
    final userId = await _currentUserId();

    // 1. Restore from disk cache if in-memory is cold.
    if (_conversationsCache == null) {
      _restoreConversationsCache(userId);
    }

    // 2. Return in-memory if fresh enough.
    if (_conversationsCache != null && _conversationsFetchedAt != null) {
      final age = DateTime.now().difference(_conversationsFetchedAt!);
      if (age < _conversationsTtl) return _conversationsCache!;
    }

    // 3. Deduplicate in-flight fetches.
    final inFlight = _conversationsInFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchConversationsFresh(userId);
    _conversationsInFlight = future;
    try {
      final data = await future;
      _conversationsCache = data;
      _conversationsFetchedAt = DateTime.now();
      // Persist to disk.
      if (userId.isNotEmpty) {
        await _cacheService.write(
          _conversationsCacheKey(userId),
          data.map((c) => c.toJson()).toList(),
        );
      }
      return data;
    } catch (e) {
      // On network failure, return disk-cached data if available.
      if (e is DioException && _conversationsCache != null) {
        return _conversationsCache!;
      }
      rethrow;
    } finally {
      _conversationsInFlight = null;
    }
  }

  void _restoreConversationsCache(String userId) {
    if (userId.isEmpty) return;
    final entry = _cacheService.read(
      _conversationsCacheKey(userId),
      maxAge: _conversationsTtl,
    );
    if (entry == null || entry.data is! List) return;
    try {
      _conversationsCache = (entry.data as List)
          .whereType<Map<String, dynamic>>()
          .map(ChatConversationModel.fromJson)
          .toList();
      _conversationsFetchedAt = entry.savedAt;
    } catch (_) {
      // Ignore malformed cache.
    }
  }

  Future<List<ChatConversationModel>> _fetchConversationsFresh(
    String userId,
  ) async {
    final me = userId.isNotEmpty ? userId : await _currentUserId();
    final rows = await _api.getList(ApiConstants.conversations);
    final conversations = <ChatConversationModel>[];

    for (final raw in rows.whereType<Map<String, dynamic>>()) {
      final id = (raw['id'] ?? '').toString();
      if (id.isEmpty) continue;

      ChatMessageModel? latest;
      final lastText = (raw['lastMessageText'] ?? '').toString();
      final lastAtStr = (raw['lastMessageAt'] ?? '').toString();
      final lastSenderId = (raw['lastMessageSenderId'] ?? '').toString();
      final lastSenderName = (raw['lastMessageSenderName'] ?? '').toString();
      if (lastText.isNotEmpty && lastAtStr.isNotEmpty) {
        final ts = DateTime.tryParse(lastAtStr) ?? DateTime.now();
        latest = ChatMessageModel(
          id: '',
          senderId: lastSenderId,
          senderName: lastSenderId == me
              ? 'You'
              : (lastSenderName.isEmpty ? 'User' : lastSenderName),
          content: lastText,
          timestamp: ts,
          isRead: lastSenderId == me,
          type: MessageType.text,
          readReceipts: const [],
        );
      }

      String? avatarPath;
      final isGroup = (raw['type'] ?? 'group').toString() != 'direct';
      if (isGroup) {
        final fileId = raw['avatarFileId']?.toString();
        if (fileId != null && fileId.isNotEmpty) {
          avatarPath = ApiConstants.fileDownload(fileId);
        }
      } else {
        final participants = raw['participants'] as List?;
        if (participants != null) {
          for (final p in participants) {
            if (p is Map<String, dynamic> && p['id'] != me) {
              final fileId = p['profileImageFileId']?.toString();
              if (fileId != null && fileId.isNotEmpty) {
                avatarPath = ApiConstants.fileDownload(fileId);
              }
              break;
            }
          }
        }
      }

      final List<String> pIds = [];
      if (!isGroup) {
        final participants = raw['participants'] as List?;
        if (participants != null) {
          for (final p in participants) {
            if (p is Map<String, dynamic>) {
              final pid = p['id']?.toString();
              if (pid != null && pid.isNotEmpty) {
                pIds.add(pid);
              }
            }
          }
        }
      }

      conversations.add(
        ChatConversationModel(
          id: id,
          title: (raw['title'] ?? 'Conversation').toString(),
          isGroup: isGroup,
          participantIds: pIds,
          lastMessage: latest,
          unreadCount: raw['unreadCount'] as int? ?? 0,
          avatarPath: avatarPath,
        ),
      );
    }

    return conversations;
  }

  // ── Messages ────────────────────────────────────────────────

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    // Bypass memory cache for pagination (cursor-based older-page loads).
    if (before != null && before.isNotEmpty) {
      return _fetchMessagesFresh(conversationId, before: before, limit: limit);
    }

    final cached = _messagesCache[conversationId];

    // 1. Restore from disk if in-memory is cold.
    if (cached == null) {
      _restoreMessagesCache(conversationId);
    }

    // 2. Return in-memory if fresh enough.
    final memCached = _messagesCache[conversationId];
    final memFetchedAt = _messagesFetchedAt[conversationId];
    if (memCached != null && memFetchedAt != null) {
      final age = DateTime.now().difference(memFetchedAt);
      if (age < _messagesTtl) return memCached;
    }

    // 3. Deduplicate in-flight.
    final inFlight = _messagesInFlight[conversationId];
    if (inFlight != null) return inFlight;

    final future = _fetchMessagesFresh(conversationId, limit: limit);
    _messagesInFlight[conversationId] = future;
    try {
      final data = await future;
      _messagesCache[conversationId] = data;
      _messagesFetchedAt[conversationId] = DateTime.now();
      // Persist to disk (keep last 100 messages per conversation).
      final toCache = data.length > 100
          ? data.sublist(data.length - 100)
          : data;
      await _cacheService.write(
        _messagesCacheKey(conversationId),
        toCache.map((m) => m.toJson()).toList(),
      );
      return data;
    } catch (e) {
      if (e is DioException && _messagesCache[conversationId] != null) {
        return _messagesCache[conversationId]!;
      }
      rethrow;
    } finally {
      _messagesInFlight.remove(conversationId);
    }
  }

  void _restoreMessagesCache(String conversationId) {
    final entry = _cacheService.read(
      _messagesCacheKey(conversationId),
      maxAge: _messagesTtl,
    );
    if (entry == null || entry.data is! List) return;
    try {
      _messagesCache[conversationId] = (entry.data as List)
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList();
      _messagesFetchedAt[conversationId] = entry.savedAt;
    } catch (_) {
      // Ignore malformed cache.
    }
  }

  Future<List<ChatMessageModel>> _fetchMessagesFresh(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    final me = await _currentUserId();
    // Backend returns { messages: [...], hasMore: bool }.
    // Pagination is cursor-based: pass 'before' = oldest message ID already held.
    final params = <String, dynamic>{'limit': limit};
    if (before != null && before.isNotEmpty) params['before'] = before;
    final raw = await _api.get(
      ApiConstants.conversationMessages(conversationId),
      queryParameters: params,
    );
    final rows = (raw['messages'] as List? ?? const [])
        .whereType<Map<String, dynamic>>();

    final messages = rows.map((m) => _mapMessage(m, me)).toList();
    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return messages;
  }

  // ── Mutations ───────────────────────────────────────────────

  @override
  Future<ChatMessageModel> sendMessage(
    String conversationId,
    String content,
  ) async {
    final me = await _currentUserId();
    final raw = await _api.post(
      ApiConstants.conversationMessages(conversationId),
      data: {'text': content},
    );
    final sent = _mapMessage(raw, me);

    // Optimistically update in-memory and disk cache.
    final existing = _messagesCache[conversationId] ?? const [];
    final updated = [...existing, sent];
    _messagesCache[conversationId] = updated;
    _messagesFetchedAt[conversationId] = DateTime.now();
    _conversationsFetchedAt = null; // Invalidate conversation list.

    final toCache = updated.length > 100
        ? updated.sublist(updated.length - 100)
        : updated;
    unawaited(
      _cacheService.write(
        _messagesCacheKey(conversationId),
        toCache.map((m) => m.toJson()).toList(),
      ),
    );

    return sent;
  }

  @override
  Future<ChatMessageModel> sendImageMessage(
    String conversationId,
    String imagePath,
  ) async {
    final uploadResponse = await _api.uploadFile(
      ApiConstants.chatUpload,
      imagePath,
      fieldName: 'file',
    );

    final fileId = (uploadResponse['fileId'] ?? '').toString();
    if (fileId.isEmpty) throw Exception('Failed to upload image');

    // Use the Cloudinary CDN URL directly from the upload response.
    // This avoids an extra /files/:id/download redirect and makes
    // Image.network work without auth headers.
    final directUrl = (uploadResponse['url'] ?? '').toString();

    final me = await _currentUserId();
    final raw = await _api.post(
      ApiConstants.conversationMessages(conversationId),
      data: {'mediaFileId': fileId},
    );
    // Merge the direct URL into the raw response so _mapMessage picks it up.
    final enriched = Map<String, dynamic>.from(raw)
      ..['_directMediaUrl'] = directUrl;
    final sent = _mapMessage(enriched, me);

    final existing = _messagesCache[conversationId] ?? const [];
    final updated = [...existing, sent];
    _messagesCache[conversationId] = updated;
    _messagesFetchedAt[conversationId] = DateTime.now();
    _conversationsFetchedAt = null;

    final toCache = updated.length > 100
        ? updated.sublist(updated.length - 100)
        : updated;
    unawaited(
      _cacheService.write(
        _messagesCacheKey(conversationId),
        toCache.map((m) => m.toJson()).toList(),
      ),
    );

    return sent;
  }

  @override
  Future<void> markRead(String conversationId, String messageId) async {
    try {
      await _api.post(
        '${ApiConstants.conversations}/$conversationId/messages/$messageId/read',
      );
    } catch (_) {
      // Ignore errors if read receipt fails
    }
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

    // Invalidate conversations cache so the new one shows up.
    _conversationsCache = null;
    _conversationsFetchedAt = null;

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

  // ── Helpers ─────────────────────────────────────────────────

  ChatMessageModel _mapMessage(Map<String, dynamic> raw, String me) {
    final senderId = (raw['senderId'] ?? '').toString();
    final senderName = (raw['senderName'] ?? '').toString();
    final text = (raw['text'] ?? '').toString();
    final mediaFileId = (raw['mediaFileId'] ?? '').toString();
    final mediaType = (raw['mediaType'] ?? '').toString();
    final mediaName = (raw['mediaName'] ?? '').toString();
    final mediaMimeType = (raw['mediaMimeType'] ?? '').toString();
    final senderProfileImage = (raw['senderProfileImage'] ?? '').toString();
    final senderRole = (raw['senderRole'] ?? '').toString();
    final senderGrade = (raw['senderGrade'] ?? '').toString();
    final createdAt =
        DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
        DateTime.now();
    final type = _resolveMessageType(mediaType);
    // Prefer _directMediaUrl (set when we just uploaded and have the CDN URL
    // immediately), then fall back to constructing from fileBaseUrl + download.
    final directUrl = (raw['_directMediaUrl'] ?? '').toString();
    final mediaUrl = directUrl.isNotEmpty
        ? directUrl
        : mediaFileId.isEmpty
        ? null
        : '${ApiConstants.fileBaseUrl}${ApiConstants.fileDownload(mediaFileId)}';
    return ChatMessageModel(
      id: (raw['id'] ?? '').toString(),
      senderId: senderId,
      senderName: senderId == me
          ? 'You'
          : (senderName.isEmpty ? 'User' : senderName),
      content: text,
      timestamp: createdAt,
      isRead: senderId == me,
      type: type,
      senderProfileImage: senderProfileImage.isEmpty
          ? null
          : senderProfileImage,
      senderRole: senderRole.isEmpty ? null : senderRole,
      senderGrade: senderGrade.isEmpty ? null : senderGrade,
      mediaFileId: mediaFileId.isEmpty ? null : mediaFileId,
      mediaUrl: mediaUrl,
      mediaType: mediaType.isEmpty ? null : mediaType,
      mediaName: mediaName.isEmpty ? null : mediaName,
      mediaMimeType: mediaMimeType.isEmpty ? null : mediaMimeType,
      readReceipts: const [],
    );
  }

  MessageType _resolveMessageType(String mediaType) {
    final type = mediaType.toLowerCase();
    if (type == 'image') return MessageType.image;
    if (type == 'video' || type == 'audio' || type == 'file') {
      return MessageType.file;
    }
    return MessageType.text;
  }

  Future<String> _currentUserId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  // ── Search / Social ─────────────────────────────────────────

  @override
  Future<List<ChatContactModel>> searchUsers(String query) async {
    try {
      final me = await _currentUserId();
      final myUser = await _storage.getUser();
      final myGrade = (myUser?['grade'] ?? '').toString();
      final mySection = (myUser?['section'] ?? '').toString();
      final normalizedQuery = query.trim().toLowerCase();

      final teachers = await _fetchAssignedTeachers(me, normalizedQuery);
      final students = await _fetchClassmates(
        normalizedQuery,
        me,
        myGrade,
        mySection,
      );

      return [...teachers, ...students];
    } catch (e) {
      return [];
    }
  }

  Future<List<ChatContactModel>> _fetchAssignedTeachers(
    String studentId,
    String query,
  ) async {
    if (studentId.isEmpty) return [];
    final data = await _api.get(ApiConstants.studentTeachers(studentId));
    final teachers = (data['teachers'] as List?) ?? const [];
    return teachers
        .whereType<Map<String, dynamic>>()
        .map((json) {
          final subjects =
              (json['subjects'] as List?)?.whereType<String>().toList() ??
              const <String>[];
          final subjectLabel = subjects.isEmpty ? null : subjects.join(', ');
          return ChatContactModel(
            id: (json['id'] ?? '').toString(),
            firstName: (json['firstName'] ?? '').toString(),
            lastName: (json['lastName'] ?? '').toString(),
            role: 'teacher',
            subject: subjectLabel,
          );
        })
        .where((contact) => _matchesQuery(contact, query))
        .toList();
  }

  Future<List<ChatContactModel>> _fetchClassmates(
    String query,
    String me,
    String myGrade,
    String mySection,
  ) async {
    if (myGrade.isEmpty) return [];
    final rows = await _api.getList(
      ApiConstants.usersSearch,
      queryParameters: {'q': query},
    );

    return rows
        .whereType<Map<String, dynamic>>()
        .where((json) {
          final userId = (json['id'] ?? '').toString();
          final role = (json['role'] ?? '').toString().toLowerCase();
          final grade = (json['grade'] ?? '').toString();
          final section = (json['section'] ?? '').toString();

          if (userId == me) return false;
          if (role != 'student') return false;
          if (grade != myGrade) return false;
          if (mySection.isNotEmpty && section != mySection) return false;

          if (query.isEmpty) return true;
          final fullName =
              '${(json['firstName'] ?? '').toString()} ${(json['lastName'] ?? '').toString()}'
                  .trim()
                  .toLowerCase();
          return fullName.contains(query);
        })
        .map((json) => ChatContactModel.fromJson(json))
        .toList();
  }

  bool _matchesQuery(ChatContactModel contact, String query) {
    if (query.isEmpty) return true;
    final name = contact.fullName.toLowerCase();
    final subject = (contact.subject ?? '').toLowerCase();
    return name.contains(query) || subject.contains(query);
  }

  // ── Missing interface methods ──────────────────────────────

  @override
  Future<ChatMessageModel> sendFileMessage(
    String conversationId,
    String filePath,
  ) async {
    // Delegate to image upload path — both send a file via multipart.
    return sendImageMessage(conversationId, filePath);
  }

  @override
  Future<List<ChatMemberModel>> fetchConversationMembers(
    String conversationId,
  ) async {
    try {
      // /conversations/:id/members returns 404 — extract from the conversation.
      final conv = await _api.get(
        '${ApiConstants.conversations}/$conversationId',
      );
      final members = (conv['members'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final participants = (conv['participants'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final seen = <String>{};
      final result = <ChatMemberModel>[];
      for (final m in [...members, ...participants]) {
        final id = m['id'] as String? ?? m['userId'] as String? ?? '';
        if (id.isNotEmpty && seen.add(id)) {
          result.add(ChatMemberModel.fromJson(m));
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  // ── Connections (not supported by backend — no-op stubs) ──────────────────

  @override
  Future<void> cancelConnection(String connectionId) async {}

  @override
  Future<ConnectionModel> requestConnection(String recipientId) async {
    throw UnimplementedError('Connection requests are not supported.');
  }

  @override
  Future<ConnectionModel> acceptConnection(String connectionId) async {
    throw UnimplementedError('Connection requests are not supported.');
  }

  @override
  Future<ConnectionModel> rejectConnection(String connectionId) async {
    throw UnimplementedError('Connection requests are not supported.');
  }

  @override
  Future<Map<String, List<ConnectionModel>>> fetchConnections() async {
    return {'sent': [], 'received': []};
  }

  // ── Block / Unblock via conversation (POST/DELETE /conversations/:id/block) ─
  // The backend does NOT have /blocked-users. Block is per-conversation.
  // These methods accept a conversationId (stored as blockedId in callers).

  @override
  Future<BlockedUserModel> blockUser(String conversationId) async {
    await _api.post('${ApiConstants.conversations}/$conversationId/block');
    return BlockedUserModel(
      id: conversationId,
      blockerId: '',
      blockedId: conversationId,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<void> unblockUser(String conversationId) async {
    await _api.delete('${ApiConstants.conversations}/$conversationId/block');
  }

  @override
  Future<List<BlockedUserModel>> fetchBlockedUsers() async {
    // Backend does not expose a blocked-users list endpoint.
    return [];
  }

  // ── Interaction profile (not in backend — return minimal data from members) ─

  @override
  Future<ChatInteractionProfile> fetchInteractionProfile(String userId) async {
    try {
      final data = await _api.get(ApiConstants.userById(userId));
      return ChatInteractionProfile(
        id: (data['id'] ?? userId).toString(),
        firstName: (data['firstName'] ?? '').toString(),
        lastName: (data['lastName'] ?? '').toString(),
        role: (data['role'] ?? '').toString(),
        grade: data['grade'] as String?,
        profileImagePath: data['profileImageFileId'] as String?,
        totalXp: 0,
        connectionStatus: 'none',
        isBlocked: false,
      );
    } catch (_) {
      return ChatInteractionProfile(
        id: userId,
        firstName: 'Unknown',
        lastName: '',
        role: '',
        totalXp: 0,
        connectionStatus: 'none',
        isBlocked: false,
      );
    }
  }
}

// Fire-and-forget helper — avoids unawaited Future warnings.
void unawaited(Future<void> future) {
  future.ignore();
}
