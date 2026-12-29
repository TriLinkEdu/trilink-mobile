import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/chat_realtime_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/error_widget.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../shared/widgets/profile_avatar.dart';
import '../../shared/widgets/student_page_background.dart';
import '../cubit/chat_conversation_cubit.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import '../widgets/chat_bubble.dart';

class ChatConversationScreen extends StatelessWidget {
  final String conversationId;
  final String title;

  const ChatConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ChatConversationCubit(
        sl<StudentChatRepository>(),
        conversationId,
        realtime: sl<ChatRealtimeService>(),
        myUserId: sl<StorageService>().currentUserId,
      )..loadIfNeeded(),
      child: _ChatConversationView(
        conversationId: conversationId,
        title: title,
      ),
    );
  }
}

class _ChatConversationView extends StatefulWidget {
  final String conversationId;
  final String title;

  const _ChatConversationView({
    required this.conversationId,
    required this.title,
  });

  @override
  State<_ChatConversationView> createState() => _ChatConversationViewState();
}

class _ChatConversationViewState extends State<_ChatConversationView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;
  String _currentUserId = '';
  late final ChatConversationCubit _cubit;

  Timer? _typingDebounce;
  bool _typingSent = false;

  @override
  void initState() {
    super.initState();
    // Resolve synchronously so the very first paint aligns own messages
    // correctly (async resolution previously rendered them as the other party
    // until the Future completed).
    _currentUserId = sl<StorageService>().currentUserId;
    _cubit = context.read<ChatConversationCubit>();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _typingDebounce?.cancel();
    if (_typingSent) _cubit.notifyTyping(false);
    _controller.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Near the top → pull older history.
    if (_scrollController.position.pixels <= 80) {
      _cubit.loadOlder();
    }
  }

  void _onTextChanged(String value) {
    if (!_typingSent && value.trim().isNotEmpty) {
      _typingSent = true;
      _cubit.notifyTyping(true);
    }
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      if (_typingSent) {
        _typingSent = false;
        _cubit.notifyTyping(false);
      }
    });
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

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isSending) return;
    await _dispatchSend(text);
    if (!mounted) return;
    _controller.clear();
  }

  Future<void> _dispatchSend(
    String text, {
    MessageType type = MessageType.text,
  }) async {
    if (_isSending) return;
    setState(() => _isSending = true);

    try {
      _typingDebounce?.cancel();
      if (_typingSent) {
        _typingSent = false;
        _cubit.notifyTyping(false);
      }
      await _cubit.sendMessage(text, type: type);
      if (!mounted) return;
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

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_outlined),
                title: const Text('Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _attachPhoto();
                },
              ),
              ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: const Text('File'),
                onTap: () {
                  Navigator.pop(ctx);
                  _attachFile();
                },
              ),
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: const Text('Cancel'),
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _attachPhoto() async {
    String label = '[Image] photo.jpg';
    var usedFallback = false;
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final name = file.name.trim().isNotEmpty ? file.name : 'photo.jpg';
      label = '[Image] $name';
    } catch (_) {
      usedFallback = true;
    }
    if (!mounted) return;
    if (usedFallback) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Picker unavailable — attached a mock photo.'),
        ),
      );
    }
    await _dispatchSend(label, type: MessageType.image);
  }

  Future<void> _attachFile() async {
    String label = '[File] notes.pdf';
    var usedFallback = false;
    try {
      final result = await FilePicker.platform.pickFiles();
      if (result == null || result.files.isEmpty) return;
      final name = result.files.single.name.trim();
      label = '[File] ${name.isNotEmpty ? name : 'notes.pdf'}';
    } catch (_) {
      usedFallback = true;
    }
    if (!mounted) return;
    if (usedFallback) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Picker unavailable — attached notes.pdf.'),
        ),
      );
    }
    await _dispatchSend(label, type: MessageType.file);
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
                child: ProfileAvatar(
                  radius: 18,
                  fallbackText: widget.title,
                ),
              ),
            ),
            AppSpacing.hGapSm,
            Expanded(
              child: Text(widget.title, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      body: StudentPageBackground(
        child: Column(
          children: [
            Expanded(
              child: BlocConsumer<ChatConversationCubit, ChatConversationState>(
                // Scroll only when the *bottom* message changes (new arrival or
                // own send) — never when older history is prepended at the top.
                listenWhen: (prev, curr) =>
                    curr.messages.isNotEmpty &&
                    (prev.messages.isEmpty ||
                        prev.messages.last.id != curr.messages.last.id),
                listener: (context, state) => _scrollToBottom(),
                builder: (context, state) {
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

                  final messages = state.messages;
                  if (messages.isEmpty) {
                    return Center(
                      child: Text(
                        'No messages yet. Say hello!',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    padding: AppSpacing.paddingMd,
                    // One extra leading slot for the "loading older" spinner.
                    itemCount: messages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        if (!state.isLoadingMore) {
                          return const SizedBox.shrink();
                        }
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      final message = messages[index - 1];
                      final isMine = message.senderId == _currentUserId;
                      return ChatBubble(
                        message: message.content,
                        isMe: isMine,
                        time: DateFormat.jm().format(message.timestamp),
                        senderName: message.senderName,
                        type: message.type,
                      );
                    },
                  );
                },
              ),
            ),
            _TypingLine(),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach',
                      onPressed: _isSending ? null : _showAttachSheet,
                      icon: const Icon(Icons.attach_file_rounded),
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
            ),
          ],
        ),
      ),
    );
  }
}

/// "Someone is typing…" line driven by realtime typing events.
class _TypingLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<ChatConversationCubit, ChatConversationState>(
      buildWhen: (p, c) => p.typingUserIds != c.typingUserIds,
      builder: (context, state) {
        if (state.typingUserIds.isEmpty) return const SizedBox.shrink();
        final label = state.typingUserIds.length == 1
            ? 'typing…'
            : '${state.typingUserIds.length} people typing…';
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      },
    );
  }
}
