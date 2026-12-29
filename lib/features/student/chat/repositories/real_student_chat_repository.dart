import 'package:dio/dio.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/local_cache_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../features/auth/services/auth_service.dart';
import '../../../../core/database/app_database.dart';
import '../models/chat_models.dart';
import 'student_chat_repository.dart';

class RealStudentChatRepository implements StudentChatRepository {
  final ApiClient _api;
  final StorageService _storage;
  final LocalCacheService _cacheService;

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
    required LocalCacheService cacheService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService,
       _cacheService = cacheService;

  @override
  Future<List<ChatConversationModel>> fetchConversations() async {
    _restoreConversationsCache();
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
      await _cacheService.write(
        _conversationsCacheKey,
        data.map((item) => item.toJson()).toList(),
      );
      return data;
    } catch (_) {
      if (_conversationsCache != null) return _conversationsCache!;
      rethrow;
    } finally {
      _conversationsInFlight = null;
    }
  }

  Future<List<ChatConversationModel>> _fetchConversationsFresh() async {
    final me = await _currentUserId();
    final rows = await _api.getList(ApiConstants.conversations);
    final conversations = <ChatConversationModel>[];

    for (final raw in rows.whereType<Map<String, dynamic>>()) {
      final id = (raw['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final type = (raw['type'] ?? 'group').toString();
      final isGroup = type != 'direct';

      String title = (raw['title'] ?? 'Conversation').toString();
      String? avatarPath;
      final participants = (raw['participants'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const <Map<String, dynamic>>[];
      if (!isGroup && participants.isNotEmpty) {
        final other = participants.firstWhere(
          (p) => (p['id'] ?? '').toString() != me,
          orElse: () => participants.first,
        );
        final otherName =
            '${(other['firstName'] ?? '').toString()} ${(other['lastName'] ?? '').toString()}'
                .trim();
        if (otherName.isNotEmpty) {
          title = otherName;
        }
        avatarPath = _profilePath(other['profileImageFileId']?.toString());
      }

      final lastText = (raw['lastMessageText'] ?? '').toString();
      final lastAtRaw = (raw['lastMessageAt'] ?? '').toString();
      final lastAt = lastAtRaw.isNotEmpty
          ? DateTime.tryParse(lastAtRaw)
          : null;
      final lastMessage = lastAt == null
          ? null
          : _mapConversationPreview(
              lastText,
              lastAt,
              (raw['lastMessageSenderId'] ?? '').toString(),
              (raw['lastMessageSenderName'] ?? '').toString(),
              me,
            );

      conversations.add(
        ChatConversationModel(
          id: id,
          title: title,
          isGroup: isGroup,
          participantIds: const [],
          lastMessage: lastMessage,
          unreadCount: _asInt(raw['unreadCount'], fallback: 0),
          avatarPath: avatarPath,
        ),
      );
    }

    return conversations;
  }

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    String conversationId, {
    int offset = 0,
    int limit = 50,
  }) async {
    _restoreMessagesCache(conversationId);
    final fetchedAt = _messagesFetchedAt[conversationId];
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

    final inFlight = _messagesInFlight[conversationId];
    if (inFlight != null) return inFlight;

    final future = _fetchMessagesFresh(conversationId);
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

  @override
  List<ChatConversationModel>? getCachedConversations() => _conversationsCache;

  @override
  List<ChatMessageModel>? getCachedMessages(String conversationId) {
    _restoreMessagesCache(conversationId);
    return _messagesCache[conversationId];
  }

  @override
  void appendMessageToCache(String conversationId, ChatMessageModel message) {
    final existing = _messagesCache[conversationId] ?? const <ChatMessageModel>[];
    final updated = [...existing, message];
    _messagesCache[conversationId] = updated;
    _messagesFetchedAt[conversationId] = DateTime.now();
    // Persist asynchronously without blocking
    _persistMessages(conversationId, updated).catchError((_) {});
  }

  @override
  void updateMessageInCache(String conversationId, ChatMessageModel message) {
    if (!_messagesCache.containsKey(conversationId)) return;
    final messages = _messagesCache[conversationId]!;
    final index = messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) {
      messages[index] = message;
      _messagesFetchedAt[conversationId] = DateTime.now();
      // Persist asynchronously without blocking
      _persistMessages(conversationId, messages).catchError((_) {});
    }
  }

  @override
  void patchConversationInCache(
    String conversationId, {
    String? lastText,
    DateTime? lastAt,
    int? unreadCount,
  }) {
    if (_conversationsCache == null) return;
    _conversationsCache = _conversationsCache!.map((conversation) {
      if (conversation.id != conversationId) return conversation;
      final updatedPreview = lastAt != null && lastText != null
          ? conversation.lastMessage?.copyWith(
              content: lastText,
              timestamp: lastAt,
            )
          : conversation.lastMessage;
      return conversation.copyWith(
        lastMessage: updatedPreview,
        unreadCount: unreadCount ?? conversation.unreadCount,
      );
    }).toList();
  }

  @override
  void clearCache() {
    _conversationsCache = null;
    _conversationsFetchedAt = null;
    _conversationsInFlight = null;
    _messagesCache.clear();
    _messagesFetchedAt.clear();
    _messagesInFlight.clear();
  }

  Future<void> _restoreMessagesCacheFromSqlite(String conversationId) async {
    try {
      final rows = await AppDatabase.instance.getCachedMessages(
        conversationId,
        limit: 100,
      );
      if (rows.isEmpty) return;
      final me = await _currentUserId();
      _messagesCache[conversationId] = rows
          .map((r) => _mapMessage(r, me))
          .toList();
      // Use a past timestamp so fresh fetch is still attempted when online.
      _messagesFetchedAt[conversationId] = DateTime.now().subtract(
        const Duration(hours: 1),
      );
    } catch (_) {}
  }

  Future<List<ChatMessageModel>> _fetchMessagesFresh(
    String conversationId,
  ) async {
    final me = await _currentUserId();
    final rows = await _api.getList(
      ApiConstants.conversationMessages(conversationId),
      queryParameters: {'limit': 50, 'skip': 0},
    );

    final messages = rows
        .whereType<Map<String, dynamic>>()
        .map((raw) => _mapMessage(raw, me))
        .toList();

    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return messages;
  }

  @override
  Future<ChatMessageModel> sendMessage(
    String conversationId,
    String content, {
    String? replyToId,
  }) async {
    final me = await _currentUserId();
    try {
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
    } on DioException {
      // Offline — queue for later delivery
      await AppDatabase.instance.enqueueMutation(
        path: '/conversations/$conversationId/messages',
        method: 'POST',
        body: {'text': content},
        feature: 'chat',
      );
      rethrow;
    }
  }

  @override
  Future<ChatMessageModel> sendImageMessage(
    String conversationId,
    String imagePath,
  ) async {
    final me = await _currentUserId();
    try {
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
    } on DioException {
      // Offline — queue image message for later upload
      await AppDatabase.instance.enqueueMutation(
        path: '/conversations/$conversationId/messages',
        method: 'POST',
        body: {'mediaFilePath': imagePath},
        feature: 'chat',
      );
      rethrow;
    }
  }

  @override
  Future<ChatMessageModel> editMessage(
    String conversationId,
    String messageId,
    String newContent,
  ) async {
    final response = await _api.patch(
      '${ApiConstants.conversationMessages(conversationId)}/$messageId',
      data: {'text': newContent},
    );
    final user = await _storage.getUser();
    final me = (user?['id'] ?? '').toString();
    final updated = _mapMessage(response, me);
    
    // Update cache
    if (_messagesCache.containsKey(conversationId)) {
      final messages = _messagesCache[conversationId]!;
      final index = messages.indexWhere((m) => m.id == messageId);
      if (index >= 0) {
        messages[index] = updated;
        await _persistMessages(conversationId, messages);
      }
    }
    
    return updated;
  }

  @override
  Future<void> deleteMessage(String conversationId, String messageId) async {
    await _api.delete(
      '${ApiConstants.conversationMessages(conversationId)}/$messageId',
    );
    
    // Update cache
    if (_messagesCache.containsKey(conversationId)) {
      final messages = _messagesCache[conversationId]!;
      messages.removeWhere((m) => m.id == messageId);
      await _persistMessages(conversationId, messages);
    }
  }

  @override
  Future<void> toggleReaction(String conversationId, String messageId, String emoji) async {
    await _api.post(
      '${ApiConstants.conversationMessages(conversationId)}/$messageId/reactions',
      data: {'emoji': emoji},
    );
    // Note: Reaction state is updated via WebSocket real-time message
    // Cache will be updated when socket message arrives
  }

  @override
  Future<ChatMessageModel> sendFileMessage(
    String conversationId,
    String filePath,
  ) async {
    final uploadResponse = await _api.uploadFile(
      ApiConstants.chatUpload,
      filePath,
      fieldName: 'file',
    );

    final fileId = _extractUploadFileId(uploadResponse);
    if (fileId.isEmpty) {
      throw Exception('Failed to upload file');
    }

    final me = await _currentUserId();
    final raw = await _api.post(
      ApiConstants.conversationMessages(conversationId),
      data: {
        'mediaFileId': fileId,
        'mediaType': 'file',
        'mediaName': _fileNameFromPath(filePath),
      },
    );
    final sent = _mapMessage(raw, me);

    final existing = _messagesCache[conversationId] ?? const [];
    final updated = [...existing, sent];
    _messagesCache[conversationId] = updated;
    _messagesFetchedAt[conversationId] = DateTime.now();
    _conversationsFetchedAt = null;
    await _persistMessages(conversationId, updated);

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
  Future<List<ChatMemberModel>> fetchConversationMembers(
    String conversationId,
  ) async {
    final rows = await _api.getList(
      ApiConstants.conversationMembers(conversationId),
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map((row) {
          final member = ChatMemberModel.fromJson(row);
          return ChatMemberModel(
            userId: member.userId,
            role: member.role,
            firstName: member.firstName,
            lastName: member.lastName,
            profileImagePath: _profilePath(member.profileImagePath),
          );
        })
        .toList();
  }

  @override
  Future<ChatInteractionProfile> fetchInteractionProfile(String userId) async {
    final raw = await _api.get(
      ApiConstants.chatInteractionProfile(userId),
    );
    final profile = ChatInteractionProfile.fromJson(raw);
    return ChatInteractionProfile(
      id: profile.id,
      firstName: profile.firstName,
      lastName: profile.lastName,
      role: profile.role,
      grade: profile.grade,
      section: profile.section,
      subject: profile.subject,
      department: profile.department,
      profileImagePath: _profilePath(profile.profileImagePath),
      totalXp: profile.totalXp,
      connectionStatus: profile.connectionStatus,
      connectionId: profile.connectionId,
      isBlocked: profile.isBlocked,
    );
  }

  ChatMessageModel _mapMessage(Map<String, dynamic> raw, String me) {
    final senderId = (raw['senderId'] ?? '').toString();
    final senderName = (raw['senderName'] ?? '').toString();
    final text = _normalizeMessageText((raw['text'] ?? '').toString(), raw);
    final mediaFileId = (raw['mediaFileId'] ?? '').toString();
    final mediaType = (raw['mediaType'] ?? '').toString();
    final mediaName = (raw['mediaName'] ?? '').toString();
    final mediaMimeType = (raw['mediaMimeType'] ?? '').toString();
    final mediaSize = raw['mediaSize'];
    final senderProfileImage =
        (raw['senderProfileImage'] ?? raw['senderAvatarFileId'] ?? '').toString();
    final senderRole = (raw['senderRole'] ?? '').toString();
    final senderGrade = (raw['senderGrade'] ?? '').toString();
    final createdAt =
        DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
        DateTime.now();
    final type = _resolveMessageType(
      mediaType: mediaType,
      mediaMimeType: mediaMimeType,
      mediaName: mediaName,
      mediaFileId: mediaFileId,
    );
    final mediaUrl = mediaFileId.isEmpty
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
      mediaFileId: mediaFileId.isEmpty ? null : mediaFileId,
      mediaUrl: mediaUrl,
      mediaType: mediaType.isEmpty ? null : mediaType,
      mediaName: mediaName.isEmpty ? null : mediaName,
      mediaMimeType: mediaMimeType.isEmpty ? null : mediaMimeType,
      mediaSize: _asInt(mediaSize, fallback: 0) == 0
          ? null
          : _asInt(mediaSize, fallback: 0),
      senderProfileImage: senderProfileImage.isEmpty
          ? null
          : senderProfileImage,
      senderRole: senderRole.isEmpty ? null : senderRole,
      senderGrade: senderGrade.isEmpty ? null : senderGrade,
      replyToId: raw['replyToId'] as String?,
      replyToText: (raw['replyTo'] as Map<String, dynamic>?)?['text'] as String?,
      replyToSender: (raw['replyTo'] as Map<String, dynamic>?)?['senderName'] as String?,
    );
  }

  ChatMessageModel _mapConversationPreview(
    String text,
    DateTime createdAt,
    String senderId,
    String senderName,
    String me,
  ) {
    final trimmed = text.trim();
    MessageType type = MessageType.text;
    String preview = trimmed;
    if (trimmed.toLowerCase().startsWith('[image')) {
      type = MessageType.image;
      preview = '';
    } else if (trimmed.toLowerCase().startsWith('[file')) {
      type = MessageType.file;
      preview = '';
    }
    return ChatMessageModel(
      id: 'preview',
      senderId: senderId,
      senderName: senderId == me
          ? 'You'
          : (senderName.isEmpty ? 'User' : senderName),
      content: preview,
      timestamp: createdAt,
      isRead: senderId == me,
      type: type,
    );
  }

  String _normalizeMessageText(String text, Map<String, dynamic> raw) {
    final mediaFileId = (raw['mediaFileId'] ?? '').toString();
    if (mediaFileId.isEmpty) return text;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) return '';
    if (_looksLikeFilename(trimmed)) return '';
    return text;
  }

  MessageType _resolveMessageType({
    required String mediaType,
    required String mediaMimeType,
    required String mediaName,
    required String mediaFileId,
  }) {
    final type = mediaType.toLowerCase();
    if (type == 'image') return MessageType.image;
    if (type == 'video' || type == 'audio' || type == 'file') {
      return MessageType.file;
    }

    final mime = mediaMimeType.toLowerCase();
    if (mime.startsWith('image/')) return MessageType.image;
    if (mime.isNotEmpty) return MessageType.file;

    final name = mediaName.toLowerCase();
    if (_isImageFilename(name)) return MessageType.image;
    if (mediaFileId.isNotEmpty) return MessageType.file;

    return MessageType.text;
  }

  Future<String> _currentUserId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  static const String _conversationsCacheKey = 'chat_conversations_v1';

  static String _messagesCacheKey(String conversationId) =>
      'chat_messages_v1_$conversationId';

  void _restoreConversationsCache() {
    if (_conversationsCache != null) return;
    final entry = _cacheService.read(_conversationsCacheKey);
    if (entry == null || entry.data is! List) return;
    final cached = (entry.data as List)
        .whereType<Map<String, dynamic>>()
        .map(ChatConversationModel.fromJson)
        .toList();
    _conversationsCache = cached;
    _conversationsFetchedAt = entry.savedAt;
  }

  void _restoreMessagesCache(String conversationId) {
    if (_messagesCache.containsKey(conversationId)) return;
    final entry = _cacheService.read(_messagesCacheKey(conversationId));
    if (entry == null || entry.data is! List) return;
    final cached = (entry.data as List)
        .whereType<Map<String, dynamic>>()
        .map(ChatMessageModel.fromJson)
        .toList();
    _messagesCache[conversationId] = cached;
    _messagesFetchedAt[conversationId] = entry.savedAt;
  }

  Future<void> _persistMessages(
    String conversationId,
    List<ChatMessageModel> messages,
  ) async {
    await _cacheService.write(
      _messagesCacheKey(conversationId),
      messages.map((item) => item.toJson()).toList(),
    );
  }

  String _fileNameFromPath(String path) {
    final normalized = path.trim();
    if (normalized.isEmpty) return 'attachment';
    final segments = normalized.split(RegExp(r'[\\/]'));
    return segments.isNotEmpty ? segments.last : normalized;
  }

  bool _looksLikeFilename(String text) {
    if (text.length > 120) return false;
    if (text.contains(' ')) return false;
    return _isImageFilename(text) || _hasFileExtension(text);
  }

  bool _hasFileExtension(String text) {
    final dot = text.lastIndexOf('.');
    if (dot <= 0 || dot == text.length - 1) return false;
    final ext = text.substring(dot + 1);
    return ext.length >= 2 && ext.length <= 6;
  }

  bool _isImageFilename(String text) {
    return text.endsWith('.png') ||
        text.endsWith('.jpg') ||
        text.endsWith('.jpeg') ||
        text.endsWith('.gif') ||
        text.endsWith('.webp');
  }

  String _extractUploadFileId(Map<String, dynamic> response) {
    final topLevelId = response['id'];
    if (topLevelId is String && topLevelId.isNotEmpty) return topLevelId;

    final fileId = response['fileId'];
    if (fileId is String && fileId.isNotEmpty) return fileId;

    final nested = response['data'];
    if (nested is Map<String, dynamic>) {
      final nestedId = nested['id'];
      if (nestedId is String && nestedId.isNotEmpty) return nestedId;

      final nestedFileId = nested['fileId'];
      if (nestedFileId is String && nestedFileId.isNotEmpty) {
        return nestedFileId;
      }
    }

    return '';
  }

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
          final subjects = (json['subjects'] as List?)
                  ?.whereType<String>()
                  .toList() ??
              const <String>[];
          final subjectLabel =
              subjects.isEmpty ? null : subjects.join(', ');
          return ChatContactModel(
            id: (json['id'] ?? '').toString(),
            firstName: (json['firstName'] ?? '').toString(),
            lastName: (json['lastName'] ?? '').toString(),
            role: 'teacher',
            subject: subjectLabel,
            profileImagePath: _profilePath(
              (json['profileImageFileId'] ?? '').toString(),
            ),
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
        .map((json) => ChatContactModel(
              id: (json['id'] ?? '').toString(),
              firstName: (json['firstName'] ?? '').toString(),
              lastName: (json['lastName'] ?? '').toString(),
              role: (json['role'] ?? '').toString(),
              subject: json['subject'] as String?,
              grade: json['grade'] as String?,
              section: json['section'] as String?,
              profileImagePath: _profilePath(
                (json['profileImageFileId'] ?? '').toString(),
              ),
            ))
        .toList();
  }

  bool _matchesQuery(ChatContactModel contact, String query) {
    if (query.isEmpty) return true;
    final name = contact.fullName.toLowerCase();
    final subject = (contact.subject ?? '').toLowerCase();
    return name.contains(query) || subject.contains(query);
  }

  @override
  Future<ConnectionModel> requestConnection(String recipientId) async {
    final data = await _api.post(
      '/connections/request',
      data: {'recipientId': recipientId},
    );
    return ConnectionModel.fromJson(data);
  }

  @override
  Future<ConnectionModel> acceptConnection(String connectionId) async {
    final data = await _api.put('/connections/$connectionId/accept');
    return ConnectionModel.fromJson(data);
  }

  @override
  Future<ConnectionModel> rejectConnection(String connectionId) async {
    final data = await _api.put('/connections/$connectionId/reject');
    return ConnectionModel.fromJson(data);
  }

  @override
  Future<void> cancelConnection(String connectionId) async {
    await _api.delete('/connections/$connectionId');
  }

  @override
  Future<Map<String, List<ConnectionModel>>> fetchConnections() async {
    final data = await _api.get('/connections');
    final sent = (data['sent'] as List?)
            ?.map((json) => ConnectionModel.fromJson(json as Map<String, dynamic>))
            .toList() ??
        [];
    final received = (data['received'] as List?)
            ?.map((json) => ConnectionModel.fromJson(json as Map<String, dynamic>))
            .toList() ??
        [];
    return {'sent': sent, 'received': received};
  }

  @override
  Future<BlockedUserModel> blockUser(String blockedId) async {
    final data = await _api.post(
      '/blocked-users',
      data: {'blockedId': blockedId},
    );
    return BlockedUserModel.fromJson(data);
  }

  @override
  Future<void> unblockUser(String blockedId) async {
    await _api.delete('/blocked-users/$blockedId');
  }

  @override
  Future<List<BlockedUserModel>> fetchBlockedUsers() async {
    final rows = await _api.getList('/blocked-users');
    return rows
        .whereType<Map<String, dynamic>>()
        .map((json) => BlockedUserModel.fromJson(json))
        .toList();
  }

  String? _profilePath(String? fileId) {
    if (fileId == null || fileId.isEmpty) return null;
    if (fileId.startsWith('http')) {
      return fileId;
    }
    if (fileId.startsWith('/api/files/')) {
      return fileId;
    }
    if (fileId.startsWith('/files/')) {
      return '/api$fileId';
    }
    return ApiConstants.fileDownload(fileId);
  }

  int _asInt(dynamic value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }
}
