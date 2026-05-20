import 'dart:async';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/services/chat_socket_service.dart';
import '../../../../core/services/socket_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/error_widget.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../shared/widgets/profile_avatar.dart';
import '../../shared/widgets/student_page_background.dart';
import '../cubit/chat_conversation_cubit.dart';
import '../repositories/student_chat_repository.dart';
import '../widgets/group_chat_bubble.dart';
import '../models/chat_models.dart';
import '../widgets/chat_profile_sheet.dart';
import 'media_gallery_screen.dart';

class ChatConversationScreen extends StatelessWidget {
  final String conversationId;
  final String title;
  final bool isGroup;
  final String? avatarPath;

  const ChatConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.isGroup = false,
    this.avatarPath,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          ChatConversationCubit(sl<StudentChatRepository>(), sl<ChatSocketService>(), conversationId)
            ..loadIfNeeded(),
      child: _ChatConversationView(
        conversationId: conversationId,
        title: title,
        isGroup: isGroup,
        avatarPath: avatarPath,
      ),
    );
  }
}

class _ChatConversationView extends StatefulWidget {
  final String conversationId;
  final String title;
  final bool isGroup;
  final String? avatarPath;

  const _ChatConversationView({
    required this.conversationId,
    required this.title,
    required this.isGroup,
    required this.avatarPath,
  });

  @override
  State<_ChatConversationView> createState() => _ChatConversationViewState();
}

class _ChatConversationViewState extends State<_ChatConversationView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;
  String _currentUserId = '';
  String _typingText = '';
  Timer? _typingClearTimer;
  StreamSubscription<Map<String, dynamic>>? _typingSub;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserId();
    _scrollController.addListener(_onScroll);
    _typingSub = SocketService().typingUpdateStream.listen(_onTypingUpdate);
  }

  void _onTypingUpdate(Map<String, dynamic> data) {
    final convId = (data['conversationId'] ?? '').toString();
    if (convId != widget.conversationId) return;
    final userId = (data['userId'] ?? '').toString();
    if (userId == _currentUserId) return;
    final isTyping = data['isTyping'] == true;
    if (!isTyping) {
      _typingClearTimer?.cancel();
      if (mounted) setState(() => _typingText = '');
      return;
    }
    // Backend does not send userName — look up from loaded members.
    String name = 'Someone';
    if (mounted) {
      try {
        final members = context.read<ChatConversationCubit>().state.members;
        final match = members.where((m) => m.userId == userId).firstOrNull;
        if (match != null) {
          final full = '${match.firstName} ${match.lastName}'.trim();
          if (full.isNotEmpty) name = full;
        }
      } catch (_) {}
    }
    _typingClearTimer?.cancel();
    if (mounted) setState(() => _typingText = '$name is typing…');
    _typingClearTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _typingText = '');
    });
  }

  void _onScroll() {
    if (_scrollController.position.pixels <= _scrollController.position.minScrollExtent + 50) {
      context.read<ChatConversationCubit>().loadMoreMessages();
    }
  }

  Future<void> _loadCurrentUserId() async {
    final user = await sl<StorageService>().getUser();
    if (!mounted) return;
    setState(() {
      _currentUserId = (user?['id'] ?? '').toString();
    });
  }

  @override
  void dispose() {
    _typingSub?.cancel();
    _typingClearTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onTextChanged(String value) {
    SocketService().sendTyping(widget.conversationId, value.isNotEmpty);
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isSending) return;
    SocketService().sendTyping(widget.conversationId, false);

    setState(() => _isSending = true);

    try {
      final replyToId = context.read<ChatConversationCubit>().state.replyingTo?.id;
      await context.read<ChatConversationCubit>().sendMessage(text, replyToId: replyToId);
      if (!mounted) return;
      _controller.clear();
      setState(() => _isSending = false);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to send message.')));
    }
  }

  Future<void> _pickAndSendImage() async {
    if (_isSending) return;

    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(source: ImageSource.gallery);
      
      if (image == null) return;

      setState(() => _isSending = true);

      await context.read<ChatConversationCubit>().sendImageMessage(image.path);
      
      if (!mounted) return;
      setState(() => _isSending = false);
      _scrollToBottom();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Image sent!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send image')),
      );
    }
  }

  Future<void> _pickAndSendFile() async {
    if (_isSending) return;

    try {
      final result = await FilePicker.platform.pickFiles();
      if (result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null || path.isEmpty) return;

      setState(() => _isSending = true);
      await context.read<ChatConversationCubit>().sendFileMessage(path);

      if (!mounted) return;
      setState(() => _isSending = false);
      _scrollToBottom();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File sent!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send file')),
      );
    }
  }

  void _showProfileSheet(String userId, ChatMemberModel? member) {
    if (userId.isEmpty) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ChatProfileSheet(
        userId: userId,
        currentUserId: _currentUserId,
        member: member,
        repository: sl<StudentChatRepository>(),
      ),
    );
  }

  void _openImageViewer(String imageUrl) {
    if (imageUrl.isEmpty) return;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(
          child: Image.network(imageUrl, fit: BoxFit.contain),
        ),
      ),
    );
  }

  Future<void> _openAttachment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open attachment')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Hero(
              tag: 'chat-avatar-${widget.conversationId}',
              child: Material(
                type: MaterialType.transparency,
                child: BlocBuilder<ChatConversationCubit, ChatConversationState>(
                  builder: (context, state) {
                    final isOnline = !widget.isGroup && 
                        state.members.isNotEmpty && 
                        state.members.any((m) => m.isOnline);
                    return Stack(
                      children: [
                        ProfileAvatar(
                          radius: 18,
                          profileImagePath: widget.avatarPath,
                          fallbackText: widget.title,
                        ),
                        if (isOnline)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            AppSpacing.hGapSm,
            Expanded(
              child: BlocBuilder<ChatConversationCubit, ChatConversationState>(
                builder: (context, state) {
                  final isOnline = !widget.isGroup && 
                      state.members.isNotEmpty && 
                      state.members.any((m) => m.isOnline);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.title, overflow: TextOverflow.ellipsis),
                      if (isOnline)
                        const Text(
                          'Online',
                          style: TextStyle(fontSize: 12, color: Colors.green),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: _showSearchDialog,
          ),
          IconButton(
            icon: const Icon(Icons.photo_library),
            onPressed: _openMediaGallery,
          ),
        ],
      ),
      body: StudentPageBackground(
        child: Column(
          children: [
            Expanded(
              child: BlocBuilder<ChatConversationCubit, ChatConversationState>(
                builder: (context, state) {
                  if (_typingText.isNotEmpty &&
                      state.status == ConversationStatus.loaded) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _scrollToBottom(),
                    );
                  }
                  final loading =
                      state.status == ConversationStatus.initial ||
                      state.status == ConversationStatus.loading;
                  if (loading) {
                    return const Padding(
                      padding: AppSpacing.paddingLg,
                      child: ShimmerList(),
                    );
                  }

                  if (state.status == ConversationStatus.error) {
                    return AppErrorWidget(
                      message: state.errorMessage ?? 'Unable to load messages.',
                      onRetry: () =>
                          context.read<ChatConversationCubit>().loadMessages(),
                    );
                  }

                  final membersById = {
                    for (final member in state.members) member.userId: member,
                  };
                  final showSenderNames =
                      widget.isGroup || state.members.length > 2;
                  final cubit = context.read<ChatConversationCubit>();
                  final messages = cubit.filteredMessages;
                  return Column(
                    children: [
                      if (state.searchQuery.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.all(8),
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${messages.length} result(s) for "${state.searchQuery}"'),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => cubit.clearSearch(),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                    controller: _scrollController,
                    padding: AppSpacing.paddingMd,
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isMine = message.senderName == 'You';
                      final member = membersById[message.senderId];
                      final avatarPath = member?.profileImagePath ??
                          message.senderProfileImage;
                      final role =
                          (member?.role ?? message.senderRole ?? '').toLowerCase();
                      final roleLabel = role == 'teacher'
                          ? 'Teacher'
                          : role == 'student'
                              ? 'Classmate'
                              : null;

                      return GroupChatBubble(
                          message: message,
                          isMe: isMine,
                          time: DateFormat.jm().format(message.timestamp),
                          onAvatarTap: () =>
                              _showProfileSheet(message.senderId, member),
                          onImageTap: message.type == MessageType.image &&
                                  message.mediaUrl != null
                              ? () => _openImageViewer(message.mediaUrl!)
                              : null,
                          onAttachmentTap: message.type == MessageType.file &&
                                  message.mediaUrl != null
                              ? () => _openAttachment(message.mediaUrl!)
                              : null,
                          onLongPress: isMine ? () => _showMessageActions(message) : null,
                        );
                      return GroupChatBubble(
                        message: message,
                        isMe: isMine,
                        time: DateFormat.jm().format(message.timestamp),
                        onAvatarTap: () =>
                            _showProfileSheet(message.senderId, member),
                        onImageTap: message.type == MessageType.image &&
                                message.mediaUrl != null
                            ? () => _openImageViewer(message.mediaUrl!)
                            : null,
                        onAttachmentTap: message.type == MessageType.file &&
                                message.mediaUrl != null
                            ? () => _openAttachment(message.mediaUrl!)
                            : null,
                        onLongPress: isMine ? () => _showMessageActions(message) : null,
                      );
                    },
                  )),
                      if (_typingText.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _typingText,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BlocBuilder<ChatConversationCubit, ChatConversationState>(
                    builder: (context, state) {
                      if (state.replyingTo == null) return const SizedBox.shrink();
                      return Container(
                        padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
                        child: Row(
                          children: [
                            const Icon(Icons.reply, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Replying to ${state.replyingTo!.senderName}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    state.replyingTo!.content,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => context.read<ChatConversationCubit>().cancelReply(),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.attach_file),
                      onPressed: _pickAndSendFile,
                      tooltip: 'Send file',
                    ),
                    IconButton(
                      icon: const Icon(Icons.image_outlined),
                      onPressed: _pickAndSendImage,
                      tooltip: 'Send image',
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: 800,
                        textInputAction: TextInputAction.send,
                        onChanged: _onTextChanged,
                        onSubmitted: (_) => _sendMessage(),
                        decoration: InputDecoration(
                          hintText: 'Type a message',
                          filled: true,
                          fillColor: theme.colorScheme.surfaceContainerLow,
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.borderXxl,
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          counterText: '',
                        ),
                      ),

                    ),
                    AppSpacing.hGapSm,
                    FloatingActionButton.small(
                      tooltip: 'Send message',
                      onPressed: _isSending ? null : _sendMessage,
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessageActions(ChatMessageModel message) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_reaction_outlined),
              title: const Text('React'),
              onTap: () {
                Navigator.pop(context);
                _showReactionPicker(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(context);
                context.read<ChatConversationCubit>().setReplyingTo(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(context);
                _editMessage(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context);
                _deleteMessage(message);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _editMessage(ChatMessageModel message) {
    final controller = TextEditingController(text: message.content);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Message'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Message'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                context.read<ChatConversationCubit>().editMessage(message.id, controller.text.trim());
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _deleteMessage(ChatMessageModel message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Message'),
        content: const Text('Are you sure you want to delete this message?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              context.read<ChatConversationCubit>().deleteMessage(message.id);
              Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showReactionPicker(ChatMessageModel message) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SizedBox(
        height: 300,
        child: EmojiPicker(
          onEmojiSelected: (category, emoji) {
            context.read<ChatConversationCubit>().toggleReaction(message.id, emoji.emoji);
            Navigator.pop(context);
          },
        ),
      ),
    );
  }

  void _showSearchDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Search Messages'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Enter search query',
            prefixIcon: Icon(Icons.search),
          ),
          onSubmitted: (query) {
            if (query.trim().isNotEmpty) {
              context.read<ChatConversationCubit>().setSearchQuery(query.trim());
            }
            Navigator.pop(context);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                context.read<ChatConversationCubit>().setSearchQuery(controller.text.trim());
              }
              Navigator.pop(context);
            },
            child: const Text('Search'),
          ),
        ],
      ),
    );
  }

  void _openMediaGallery() {
    final messages = context.read<ChatConversationCubit>().state.messages;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaGalleryScreen(messages: messages),
      ),
    );
  }
}
