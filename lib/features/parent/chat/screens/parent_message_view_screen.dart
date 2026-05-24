import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import '../../../../core/models/chat_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/socket_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/database/app_database.dart';
import '../../../../features/auth/services/auth_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import 'parent_conversation_info_screen.dart';

final sl = GetIt.instance;

class ParentMessageViewScreen extends StatefulWidget {
  final String conversationId;
  final String teacherName;
  final String subject;

  const ParentMessageViewScreen({
    super.key,
    required this.conversationId,
    this.teacherName = 'Unknown',
    this.subject = '',
  });

  @override
  State<ParentMessageViewScreen> createState() =>
      _ParentMessageViewScreenState();
}

class _ParentMessageViewScreenState extends State<ParentMessageViewScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  bool _sending = false;
  bool _uploading = false;
  String? _blockedNotice;

  List<ChatMessage> _messages = [];
  String? _nextCursor;

  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _editController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final Map<String, GlobalKey> _messageKeys = {};

  // Real-time
  StreamSubscription? _msgSub;
  StreamSubscription? _msgUpdateSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _readSub;
  StreamSubscription? _presenceSub;
  bool _showNewMessageButton = false;

  // Typing
  Timer? _typingTimer;
  final Map<String, bool> _typingUsers = {};
  final Map<String, Timer> _typingAutoHideTimers = {};

  // Edit
  String _editingMessageId = '';

  // Reply
  ChatMessage? _replyTo;

  // Read receipts
  final Map<String, bool> _readByMap = {};

  // Presence
  bool _otherUserOnline = false;
  String? _otherUserId;

  // Download progress
  final Map<String, double> _downloadProgress = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadInitial();
    _scrollController.addListener(_onScroll);

    if (widget.conversationId.isNotEmpty) {
      _msgSub = SocketService().messageNewStream.listen(_onMessageNew);
      _msgUpdateSub = SocketService().messageUpdateStream.listen(
        _onMessageUpdate,
      );
      _typingSub = SocketService().typingUpdateStream.listen(_onTypingUpdate);
      _readSub = SocketService().readUpdateStream.listen(_onReadUpdate);
      _presenceSub = SocketService().presenceUpdateStream.listen(
        _onPresenceUpdate,
      );
      SocketService().joinConversation(widget.conversationId);
      _loadPresence();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SocketService().setPresence('online');
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      SocketService().setPresence('offline');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _msgSub?.cancel();
    _msgUpdateSub?.cancel();
    _typingSub?.cancel();
    _readSub?.cancel();
    _presenceSub?.cancel();
    _typingTimer?.cancel();
    for (final t in _typingAutoHideTimers.values) {
      t.cancel();
    }
    if (widget.conversationId.isNotEmpty) {
      SocketService().leaveConversation(widget.conversationId);
    }
    _messageController.dispose();
    _editController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels <= 80 &&
        !_loadingMore &&
        _hasMore &&
        !_loading) {
      _loadMore();
    }
  }

  void _onMessageNew(Map<String, dynamic> event) {
    _handleIncomingMessageEvent(event);
  }

  void _onMessageUpdate(Map<String, dynamic> event) {
    _handleIncomingMessageEvent(event);
  }

  void _handleIncomingMessageEvent(Map<String, dynamic> event) {
    final payload = _normalizeIncomingMessagePayload(event);
    if (payload == null || payload['id'] == null) return;
    if (payload['conversationId'] != widget.conversationId) return;

    final incoming = ChatMessage.fromJson(payload);
    if (incoming.id.isEmpty) return;
    final currentUserId = AuthService().currentUser?.id ?? '';

    // Replace optimistic bubble
    if (incoming.senderId == currentUserId) {
      final tempIdx = _messages.indexWhere(
        (m) => m.id.startsWith('temp-') && m.senderId == currentUserId,
      );
      if (tempIdx != -1) {
        setState(() => _messages[tempIdx] = incoming);
        return;
      }

      final duplicateIdx = _messages.indexWhere(
        (m) =>
            !m.id.startsWith('temp-') &&
            m.senderId == currentUserId &&
            m.text == incoming.text &&
            m.mediaFileId == incoming.mediaFileId &&
            m.mediaType == incoming.mediaType &&
            m.replyToId == incoming.replyToId,
      );
      if (duplicateIdx != -1) return;
    }

    // Update existing (edit/delete/reaction)
    final existingIdx = _messages.indexWhere((m) => m.id == incoming.id);
    if (existingIdx != -1) {
      setState(() => _messages[existingIdx] = incoming);
      return;
    }

    final isNearBottom =
        _scrollController.hasClients &&
        (_scrollController.position.maxScrollExtent -
                _scrollController.position.pixels) <=
            100;

    setState(() {
      _messages.add(incoming);
      if (!isNearBottom) _showNewMessageButton = true;
    });

    if (isNearBottom) _scrollToBottom();
  }

  Map<String, dynamic>? _normalizeIncomingMessagePayload(
    Map<String, dynamic> event,
  ) {
    final nested = event['message'];
    if (nested is Map) {
      final payload = Map<String, dynamic>.from(nested);
      payload['conversationId'] =
          payload['conversationId'] ?? event['conversationId'];
      return payload;
    }
    return event;
  }

  Future<void> _downloadFile(ChatMessage message) async {
    if (message.mediaFileId == null) return;
    try {
      final downloadUrl =
          '${ApiConstants.fileBaseUrl}/files/${message.mediaFileId!}/download';
      final token = sl<StorageService>().getAccessTokenSync();
      if (token == null) {
        if (!mounted) return;
        AppToast.error(context, 'Authentication required.');
        return;
      }

      final dio = Dio();
      final dir = await getDownloadsDirectory();
      if (dir == null) {
        if (!mounted) return;
        AppToast.error(context, 'Cannot access downloads folder.');
        return;
      }

      final fileName = message.mediaName ?? 'download';
      final savePath = '${dir.path}/$fileName';
      final fileId = message.mediaFileId!;

      ScaffoldMessenger.of(context).clearSnackBars();
      _showDownloadProgress(fileId, fileName);

      await dio.download(
        downloadUrl,
        savePath,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        onReceiveProgress: (received, total) {
          if (mounted) {
            setState(() {
              _downloadProgress[fileId] = total > 0 ? received / total : 0;
            });
          }
        },
      );

      if (!mounted) return;
      Navigator.of(context).pop();
      AppToast.success(context, 'Saved: $savePath');
      setState(() => _downloadProgress.remove(fileId));
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      AppToast.error(context, userMessage(e, fallback: 'Download failed: '));
      setState(() => _downloadProgress.remove(message.mediaFileId));
    }
  }

  void _showDownloadProgress(String fileId, String fileName) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Downloading',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(
                fileName,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 24),
              StreamBuilder<double>(
                stream: _createFileProgressStream(fileId),
                initialData: 0.0,
                builder: (context, snapshot) {
                  final progress = snapshot.data ?? 0.0;
                  return Column(
                    children: [
                      LinearProgressIndicator(value: progress, minHeight: 8),
                      const SizedBox(height: 12),
                      Text(
                        '${(progress * 100).toStringAsFixed(0)}%',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Stream<double> _createFileProgressStream(String fileId) async* {
    while (true) {
      yield _downloadProgress[fileId] ?? 0.0;
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  void _onTypingUpdate(Map<String, dynamic> event) {
    if (event['conversationId'] != widget.conversationId) return;
    final userId = event['userId'] as String? ?? '';
    final isTyping = event['isTyping'] as bool? ?? false;
    if (userId.isEmpty) return;

    _typingAutoHideTimers[userId]?.cancel();
    setState(() => _typingUsers[userId] = isTyping);

    if (isTyping) {
      _typingAutoHideTimers[userId] = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _typingUsers[userId] = false);
      });
    }
  }

  void _onReadUpdate(Map<String, dynamic> event) {
    if (event['conversationId'] != widget.conversationId) return;
    final userId = event['userId'] as String? ?? '';
    final messageId =
        event['lastReadMessageId'] as String? ??
        event['messageId'] as String? ??
        '';
    if (userId.isEmpty || messageId.isEmpty) return;

    final currentUserId = AuthService().currentUser?.id ?? '';
    if (userId == currentUserId) return;

    bool found = false;
    for (int i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (!found && m.id == messageId) found = true;
      if (found && m.senderId == currentUserId) {
        _readByMap[m.id] = true;
      }
      if (i == 0) break;
    }
    setState(() {});
  }

  void _onPresenceUpdate(Map<String, dynamic> event) {
    final userId = event['userId'] as String? ?? '';
    final isOnline = event['isOnline'] as bool? ?? false;
    if (_otherUserId != null && userId == _otherUserId) {
      setState(() => _otherUserOnline = isOnline);
    }
  }

  Future<void> _loadPresence() async {
    try {
      final conv = await ApiService().getConversation(widget.conversationId);
      final currentUserId = AuthService().currentUser?.id ?? '';
      final members = (conv['members'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final participants = (conv['participants'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final all = [...members, ...participants];

      String otherId = '';
      for (final m in all) {
        final id = m['id'] as String? ?? m['userId'] as String? ?? '';
        if (id.isNotEmpty && id != currentUserId) {
          otherId = id;
          break;
        }
      }
      if (otherId.isEmpty) return;

      _otherUserId = otherId;
      final blockedByMe = conv['blockedByMe'] as bool? ?? false;
      final blockedMe = conv['blockedMe'] as bool? ?? false;
      _blockedNotice = blockedMe
          ? 'You are blocked by this user'
          : blockedByMe
          ? 'You blocked this user'
          : null;

      final presenceMap = await ApiService().getUserPresence([otherId]);
      if (!mounted) return;

      final userPresence = presenceMap[otherId] as Map<String, dynamic>?;
      final isOnline = userPresence?['isOnline'] as bool? ?? false;
      setState(() => _otherUserOnline = isOnline);
    } catch (_) {}
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
      _hasMore = true;
      _nextCursor = null;
    });

    // 1. Show SQLite cache immediately
    if (widget.conversationId.isNotEmpty) {
      try {
        final cached = await AppDatabase.instance.getCachedMessages(
          widget.conversationId,
          limit: 50,
        );
        if (cached.isNotEmpty && mounted) {
          setState(() {
            _messages = cached.map((m) => ChatMessage.fromJson(m)).toList();
            _loading = false;
          });
          _scrollToBottom(jump: true);
        }
      } catch (_) {}
    }

    // 2. Fetch fresh from network
    try {
      final result = await ApiService().getConversationMessagesPaginated(
        widget.conversationId,
        limit: 30,
      );

      if (!mounted) return;
      final msgs = result.messages;

      // Persist to SQLite
      await AppDatabase.instance.upsertMessages(
        widget.conversationId,
        msgs.whereType<Map<String, dynamic>>().toList(),
      );

      final reversed = msgs
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList()
          .reversed
          .toList();

      setState(() {
        _messages = reversed;
        _nextCursor = msgs.isNotEmpty
            ? (msgs.first as Map)['id'] as String?
            : null;
        _hasMore = result.hasMore;
        _loading = false;
      });

      _scrollToBottom(jump: true);
      _markLastRead();
    } catch (e) {
      if (!mounted) return;
      if (_messages.isEmpty) {
        setState(() {
          _error = e is NetworkException
              ? 'You are offline. Open this chat while online at least once to enable offline viewing.'
              : userMessage(e);
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _nextCursor == null) return;
    setState(() => _loadingMore = true);

    try {
      final result = await ApiService().getConversationMessagesPaginated(
        widget.conversationId,
        before: _nextCursor,
        limit: 30,
      );

      if (!mounted) return;
      final msgs = result.messages;

      final oldExtent = _scrollController.hasClients
          ? _scrollController.position.maxScrollExtent
          : 0.0;

      final older = msgs
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList()
          .reversed
          .toList();

      setState(() {
        _messages = [...older, ..._messages];
        if (msgs.isNotEmpty) {
          _nextCursor = (msgs.first as Map)['id'] as String?;
        }
        _hasMore = result.hasMore;
        _loadingMore = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final newExtent = _scrollController.position.maxScrollExtent;
          _scrollController.jumpTo(
            _scrollController.offset + (newExtent - oldExtent),
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _markLastRead() {
    if (_messages.isEmpty || widget.conversationId.isEmpty) return;
    final lastId = _messages.last.id;
    if (lastId.isEmpty) return;
    ApiService()
        .markMessageRead(widget.conversationId, lastId)
        .catchError((_) {});
    SocketService().sendReadUpdate(widget.conversationId, lastId);
  }

  void _handleTyping(String value) {
    if (widget.conversationId.isEmpty) return;
    if (_typingTimer == null || !_typingTimer!.isActive) {
      SocketService().sendTyping(widget.conversationId, true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 3), () {
      SocketService().sendTyping(widget.conversationId, false);
    });
  }

  static const int _maxMessageLength = 4000;

  Future<void> _sendMessage({String? mediaFileId}) async {
    final text = _messageController.text.trim();
    if (text.isEmpty && mediaFileId == null) return;
    if (_sending) return;
    if (text.length > _maxMessageLength) {
      AppToast.warning(
        context,
        'Message is too long (max $_maxMessageLength characters).',
      );
      return;
    }

    final replyToId = _replyTo?.id;
    _messageController.clear();
    final replySnapshot = _replyTo;
    setState(() {
      _replyTo = null;
      _sending = true;
    });

    final tempId = 'temp-${DateTime.now().millisecondsSinceEpoch}';
    final currentUser = AuthService().currentUser;
    final optimistic = ChatMessage(
      id: tempId,
      conversationId: widget.conversationId,
      senderId: currentUser?.id ?? '',
      senderName: currentUser?.fullName ?? 'You',
      text: text.isNotEmpty ? text : '[Uploading...]',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      replyToId: replyToId,
    );
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      final body = <String, dynamic>{
        if (text.isNotEmpty) 'text': text,
        if (mediaFileId != null) 'mediaFileId': mediaFileId,
        if (replyToId != null) 'replyToId': replyToId,
      };
      final result = await ApiService().sendMessage(
        widget.conversationId,
        body,
      );
      if (!mounted) return;
      final confirmed = ChatMessage.fromJson(result);
      final idx = _messages.indexWhere((m) => m.id == tempId);
      if (idx != -1) {
        setState(() {
          _messages[idx] = confirmed;
          _blockedNotice = null;
          _sending = false;
        });
      } else {
        setState(() {
          _blockedNotice = null;
          _sending = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final isBlockedError =
          e is ApiException &&
          e.statusCode == 403 &&
          e.message.toLowerCase().contains('blocked');

      if (!isBlockedError && (text.isNotEmpty || mediaFileId != null)) {
        // Queue the message for later delivery
        await AppDatabase.instance.enqueueMutation(
          path: '/conversations/${widget.conversationId}/messages',
          method: 'POST',
          body: {
            'text': text,
            if (mediaFileId != null) 'mediaFileId': mediaFileId,
            if (replyToId != null) 'replyToId': replyToId,
          },
          feature: 'chat',
        );
        if (mounted) {
          setState(() => _sending = false);
          AppToast.error(context, 'Offline — message queued');
        }
        return;
      }

      setState(() {
        _messages.removeWhere((m) => m.id == tempId);
        _sending = false;
        _replyTo = replySnapshot;
        if (isBlockedError) {
          _blockedNotice = e.message;
        }
      });
      _messageController.text = text;
      AppToast.error(
        context,
        isBlockedError
            ? 'This conversation is blocked.'
            : 'Failed to send message.',
      );
    }
  }

  Future<void> _pickMedia(String source) async {
    String? replyToId;
    String? localPath;
    try {
      dynamic file;
      if (source == 'gallery') {
        file = await ImagePicker().pickImage(source: ImageSource.gallery);
      } else if (source == 'camera') {
        file = await ImagePicker().pickImage(source: ImageSource.camera);
      } else {
        final result = await FilePicker.platform.pickFiles(withData: true);
        if (result != null && result.files.isNotEmpty) {
          file = result.files.first;
        }
      }
      if (file == null) return;

      replyToId = _replyTo?.id;
      if (file is XFile) {
        localPath = file.path;
      } else {
        final dynamic rawPath = file.path;
        if (rawPath is String && rawPath.isNotEmpty) {
          localPath = rawPath;
        }
      }

      int? size;
      if (file is XFile) {
        final bytes = await file.readAsBytes();
        size = bytes.length;
      } else if (file.size != null) {
        size = file.size as int;
      }
      if (size != null && size > 50 * 1024 * 1024) {
        if (!mounted) return;
        AppToast.warning(context, 'File too large (max 50 MB).');
        return;
      }

      setState(() => _uploading = true);
      final dio = Dio();

      // Build upload
      List<int> bytes;
      String filename = 'attachment';
      if (file is XFile) {
        bytes = await file.readAsBytes();
        filename = file.name;
      } else {
        final dynamic rawBytes = file.bytes;
        if (rawBytes is List<int> && rawBytes.isNotEmpty) {
          bytes = rawBytes;
        } else {
          throw Exception('Cannot read file bytes');
        }
        final dynamic rawPath = file.path;
        if (rawPath is String) {
          final last = rawPath.split(RegExp(r'[\\/]')).last;
          if (last.isNotEmpty) filename = last;
        }
      }

      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });

      final token = sl<StorageService>().getAccessTokenSync();

      // Upload with progress
      final response = await dio.post(
        '${ApiConstants.baseUrl}${ApiConstants.chatUpload}',
        data: formData,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        onSendProgress: (_, __) {},
      );

      final mediaFileId = response.data['fileId'] ?? response.data['id'] ?? '';
      if (mediaFileId.isEmpty) throw Exception('No fileId returned');

      if (!mounted) return;
      setState(() => _uploading = false);
      await _sendMessage(mediaFileId: mediaFileId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);

      if (localPath != null && localPath.isNotEmpty) {
        await AppDatabase.instance.enqueueMutation(
          path: '/_offline/chat-media-message',
          method: 'POST',
          body: {
            'conversationId': widget.conversationId,
            'filePath': localPath,
            if (replyToId != null) 'replyToId': replyToId,
          },
          feature: 'chat',
        );
        AppToast.error(context, 'Offline — media message queued');
        return;
      }

      AppToast.error(context, userMessage(e, fallback: 'Upload failed: '));
    }
  }

  void _showMessageActions(ChatMessage message) {
    final currentUserId = AuthService().currentUser?.id ?? '';
    final isOwn = message.senderId == currentUserId;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: ['👍', '❤️', '😂', '😮', '😢', '🙏'].map((emoji) {
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleReaction(message, emoji);
                    },
                    child: Text(emoji, style: const TextStyle(fontSize: 28)),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 24),
            ListTile(
              leading: const Icon(Icons.reply_outlined),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _replyTo = message);
              },
            ),
            if (isOwn && !message.isDeleted) ...[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _editingMessageId = message.id;
                    _editController.text = message.text;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDelete(message);
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleReaction(ChatMessage message, String emoji) async {
    final currentUserId = AuthService().currentUser?.id ?? '';
    final idx = _messages.indexWhere((m) => m.id == message.id);

    // Optimistic update
    if (idx != -1) {
      final updated = _messages[idx].withToggledReaction(emoji, currentUserId);
      setState(() => _messages[idx] = updated);
    }

    try {
      await ApiService().toggleReaction(
        widget.conversationId,
        message.id,
        emoji,
      );
      // Server will emit message:update which _handleIncomingMessageEvent will apply
    } catch (e) {
      // Revert optimistic update on failure
      if (idx != -1 && mounted) {
        setState(() => _messages[idx] = message);
      }
      if (!mounted) return;
      AppToast.error(context, userMessage(e, fallback: 'Failed to react: '));
    }
  }

  Future<void> _confirmEdit(ChatMessage message) async {
    final newText = _editController.text.trim();
    if (newText.isEmpty) return;
    try {
      await ApiService().editMessage(
        widget.conversationId,
        message.id,
        newText,
      );
      final idx = _messages.indexWhere((m) => m.id == message.id);
      if (idx != -1 && mounted) {
        setState(() {
          _messages[idx] = _messages[idx].copyWith(
            text: newText,
            isEdited: true,
          );
          _editingMessageId = '';
          _editController.clear();
          _messageController.clear();
        });
      }
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, userMessage(e, fallback: 'Failed to edit: '));
      setState(() => _editingMessageId = '');
    }
  }

  Future<void> _confirmDelete(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Message'),
        content: const Text('Delete this message?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService().deleteMessage(widget.conversationId, message.id);
      final idx = _messages.indexWhere((m) => m.id == message.id);
      if (idx != -1 && mounted) {
        setState(() {
          _messages[idx] = _messages[idx].copyWith(
            isDeleted: true,
            text: 'This message was deleted.',
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, userMessage(e, fallback: 'Failed to delete: '));
    }
  }

  void _scrollToMessage(String messageId) {
    final key = _messageKeys[messageId];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
        alignment: 0.3,
      );
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        if (jump) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        } else {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(child: _buildBody()),
              if (_blockedNotice != null) _buildBlockedBanner(),
              _buildMessageInput(),
            ],
          ),
          if (_showNewMessageButton)
            Positioned(
              bottom: 80,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: () {
                    setState(() => _showNewMessageButton = false);
                    _scrollToBottom();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_down,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'New messages',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Build an image with auth headers for protected endpoints
  Widget _buildAuthenticatedImage(
    String url, {
    required double width,
    required double height,
  }) {
    return FutureBuilder<String?>(
      future: StorageService().accessToken,
      builder: (context, snapshot) {
        final token = snapshot.data;
        if (token == null) {
          return Container(
            width: width,
            height: height,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: const Icon(Icons.broken_image_outlined),
          );
        }
        return Image.network(
          url,
          width: width,
          height: height,
          fit: BoxFit.cover,
          headers: {'Authorization': 'Bearer $token'},
          errorBuilder: (_, __, ___) => Container(
            width: width,
            height: height,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: const Icon(Icons.broken_image_outlined),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final theme = Theme.of(context);
    final appBarColor = Color.alphaBlend(
      AppColors.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.18 : 0.07,
      ),
      theme.colorScheme.surface,
    );
    return AppBar(
      backgroundColor: appBarColor,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: Border(
        bottom: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      leading: IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new,
          color: theme.colorScheme.onSurface,
          size: 20,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.primary.withValues(alpha: 0.18),
            child: Text(
              _getInitials(widget.teacherName),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.teacherName,
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (_otherUserOnline)
                  const Text(
                    'Online',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.green,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                else if (widget.subject.isNotEmpty)
                  Text(
                    widget.subject,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                if (_typingUsers.values.any((v) => v))
                  Text(
                    'typing...',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          if (_otherUserOnline)
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(right: 8),
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.info_outline, color: theme.colorScheme.onSurface),
          onPressed: _openConversationInfo,
          tooltip: 'Conversation Info',
        ),
      ],
    );
  }

  Widget _buildBlockedBanner() {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.block_outlined, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _blockedNotice ?? 'This conversation is blocked',
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: _openConversationInfo,
            child: const Text('Check'),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading)
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SkeletonListTiles(count: 8),
      );

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'Could not load messages',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              AppButton(
                label: 'Retry',
                icon: Icons.refresh,
                onPressed: _loadInitial,
                width: 140,
                size: ButtonSize.small,
              ),
            ],
          ),
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 40,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No messages yet',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Say hello to start the conversation!',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return _buildMessageList();
  }

  Widget _buildMessageList() {
    final currentUserId = AuthService().currentUser?.id ?? '';
    final seenMessageIds = <String>{};
    final grouped = <String, List<ChatMessage>>{};
    for (final msg in _messages) {
      grouped.putIfAbsent(_dateLabel(msg.createdAt), () => []).add(msg);
    }

    final widgets = <Widget>[];
    if (_loadingMore) {
      widgets.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }
    for (final entry in grouped.entries) {
      widgets.add(_buildDateSeparator(entry.key));
      for (final msg in entry.value) {
        GlobalKey? bubbleKey;
        if (msg.id.isNotEmpty && seenMessageIds.add(msg.id)) {
          bubbleKey = _messageKeys.putIfAbsent(msg.id, () => GlobalKey());
        }
        widgets.add(_buildMessageBubble(msg, currentUserId, bubbleKey));
      }
    }

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      children: widgets,
    );
  }

  String _dateLabel(String iso) {
    try {
      final d = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = DateTime(
        now.year,
        now.month,
        now.day,
      ).difference(DateTime(d.year, d.month, d.day)).inDays;
      if (diff == 0) return 'Today';
      if (diff == 1) return 'Yesterday';
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return 'Today';
    }
  }

  Widget _buildDateSeparator(String date) {
    final divColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(child: Divider(color: divColor)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: divColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                date,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Expanded(child: Divider(color: divColor)),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage message,
    String currentUserId,
    GlobalKey? bubbleKey,
  ) {
    final isMe = message.senderId == currentUserId;
    final isSending = message.id.startsWith('temp-') && isMe;
    final theme = Theme.of(context);

    return KeyedSubtree(
      key: bubbleKey,
      child: GestureDetector(
        onTap: () => _showMessageActions(message),
        onHorizontalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 0 && !message.isDeleted) {
            setState(() => _replyTo = message);
          }
        },
        child: Padding(
          padding: EdgeInsets.only(
            bottom: 8,
            left: isMe ? 60 : 0,
            right: isMe ? 0 : 60,
          ),
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    message.senderName.isNotEmpty ? message.senderName : 'User',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (message.replyToId != null && message.replyTo != null)
                GestureDetector(
                  onTap: () => _scrollToMessage(message.replyToId!),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(color: AppColors.primary, width: 3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.replyTo!['senderName'] as String? ?? 'User',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          message.replyTo!['text'] as String? ?? '',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              if (_editingMessageId == '__inline_edit__')
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _editController,
                        autofocus: true,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.check, color: AppColors.success),
                      onPressed: () => _confirmEdit(message),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () => setState(() => _editingMessageId = ''),
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: message.isDeleted
                        ? theme.colorScheme.surfaceContainerLow
                        : isMe
                        ? AppColors.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Opacity(
                    opacity: isSending ? 0.72 : 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (message.mediaFileId != null &&
                            message.mediaType == 'image')
                          GestureDetector(
                            onTap: () => _openImageFullScreen(message),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: _buildAuthenticatedImage(
                                '${ApiConstants.fileBaseUrl}/files/${message.mediaFileId!}/download',
                                width: 200,
                                height: 150,
                              ),
                            ),
                          ),
                        if (message.mediaFileId != null &&
                            message.mediaType != null &&
                            message.mediaType != 'image')
                          GestureDetector(
                            onTap: () => _downloadFile(message),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.attach_file,
                                  size: 16,
                                  color: isMe
                                      ? Colors.white70
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  message.mediaName ?? 'File',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isMe
                                        ? Colors.white
                                        : theme.colorScheme.onSurface,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (message.text.isNotEmpty)
                          Text(
                            message.text,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: message.isDeleted
                                  ? theme.colorScheme.onSurfaceVariant
                                  : isMe
                                  ? Colors.white
                                  : theme.colorScheme.onSurface,
                              fontStyle: message.isDeleted
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                              height: 1.45,
                            ),
                          ),
                        if (isSending) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Sending...',
                            style: TextStyle(
                              fontSize: 11,
                              color: isMe
                                  ? Colors.white70
                                  : theme.colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (message.reactions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 4,
                    children: message.reactions.map((r) {
                      final isOwn = r.userIds.contains(currentUserId);
                      return GestureDetector(
                        onTap: () => _toggleReaction(message, r.emoji),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isOwn
                                ? AppColors.primary.withValues(alpha: 0.15)
                                : theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isOwn
                                  ? AppColors.primary.withValues(alpha: 0.4)
                                  : theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Text(
                            '${r.emoji} ${r.userIds.length}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatTime(message.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (message.isEdited) ...[
                      const SizedBox(width: 4),
                      Text(
                        '(edited)',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      Icon(
                        _readByMap[message.id] == true
                            ? Icons.done_all
                            : Icons.done,
                        size: 14,
                        color: _readByMap[message.id] == true
                            ? AppColors.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openImageFullScreen(ChatMessage message) {
    if (message.mediaFileId == null) return;
    final url =
        '${ApiConstants.fileBaseUrl}/files/${message.mediaFileId!}/download';
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: FutureBuilder<String?>(
                  future: sl<StorageService>().accessToken,
                  builder: (context, snapshot) {
                    final token = snapshot.data;
                    return StreamBuilder<double>(
                      stream: _createDownloadProgressStream(
                        message.mediaFileId!,
                      ),
                      initialData: 0.0,
                      builder: (context, progSnapshot) {
                        final progress = progSnapshot.data ?? 0.0;
                        return Stack(
                          children: [
                            Image.network(
                              url,
                              fit: BoxFit.contain,
                              headers: token != null
                                  ? {'Authorization': 'Bearer $token'}
                                  : {},
                              loadingBuilder: (_, child, loading) {
                                if (loading == null) return child;
                                return Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 60,
                                        height: 60,
                                        child: CircularProgressIndicator(
                                          value: progress > 0 ? progress : null,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Colors.white,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        '${(progress * 100).toStringAsFixed(0)}%',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 40,
              right: 16,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Stream<double> _createDownloadProgressStream(String fileId) async* {
    // Stream the current download progress if available
    while (true) {
      yield _downloadProgress[fileId] ?? 0.0;
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  Widget _buildMessageInput() {
    final theme = Theme.of(context);
    final inputBg = theme.colorScheme.surfaceContainerHighest;
    final isBlocked = _blockedNotice != null;
    final isEditing = _editingMessageId.isNotEmpty;
    ChatMessage? editingMessage;
    if (isEditing) {
      for (final msg in _messages) {
        if (msg.id == _editingMessageId) {
          editingMessage = msg;
          break;
        }
      }
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        10,
        12,
        MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isEditing && editingMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: AppColors.primary, width: 3),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Editing message',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          editingMessage.text,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      setState(() => _editingMessageId = '');
                      _editController.clear();
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          if (_replyTo != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: AppColors.primary, width: 3),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _replyTo!.senderName.isNotEmpty
                              ? _replyTo!.senderName
                              : 'User',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          _replyTo!.text,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () => setState(() => _replyTo = null),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          if (_uploading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                backgroundColor: inputBg,
                color: AppColors.primary,
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                icon: Icon(
                  Icons.attach_file,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onPressed: _uploading || isEditing
                    ? null
                    : _showAttachmentSheet,
              ),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TextField(
                    controller: isEditing
                        ? _editController
                        : _messageController,
                    focusNode: _focusNode,
                    decoration: InputDecoration(
                      hintText: isBlocked
                          ? 'Conversation blocked'
                          : isEditing
                          ? 'Edit message...'
                          : 'Message...',
                      hintStyle: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                    ),
                    enabled: !isBlocked,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 14.5),
                    onChanged: isBlocked ? null : _handleTyping,
                    onSubmitted: isBlocked
                        ? null
                        : (_) {
                            if (isEditing && editingMessage != null) {
                              _confirmEdit(editingMessage);
                            } else {
                              _sendMessage();
                            }
                          },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _sending || isBlocked
                    ? null
                    : () {
                        if (isEditing && editingMessage != null) {
                          _confirmEdit(editingMessage);
                        } else {
                          _sendMessage();
                        }
                      },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (_sending || isBlocked)
                        ? theme.colorScheme.surfaceContainerHigh
                        : AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: _sending
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(
                              theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : Icon(
                          isEditing ? Icons.check_rounded : Icons.send_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAttachmentSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo/Video from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia('gallery');
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia('camera');
              },
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: const Text('File'),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia('file');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ─── Helpers ────────────────────────────────────────────

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  String _formatTime(String isoString) {
    try {
      final date = DateTime.parse(isoString).toLocal();
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } catch (_) {
      return '';
    }
  }

  Future<void> _openConversationInfo() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParentConversationInfoScreen(
          conversationId: widget.conversationId,
          conversationTitle: widget.teacherName,
        ),
      ),
    );
    if (!mounted) return;
    await _loadPresence();
    if (_blockedNotice == null && mounted) {
      setState(() {});
    }
  }
}

// ── Animated typing dots ──────────────────────────────────────────────────────

class _ParentAnimatedDots extends StatefulWidget {
  @override
  State<_ParentAnimatedDots> createState() => _ParentAnimatedDotsState();
}

class _ParentAnimatedDotsState extends State<_ParentAnimatedDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final opacity = ((_ctrl.value * 3 - i).clamp(0.0, 1.0));
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Opacity(
              opacity: opacity,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
