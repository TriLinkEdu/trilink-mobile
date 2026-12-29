import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/chat_realtime_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/routes/route_names.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import 'package:trilink_mobile/core/widgets/branded_refresh.dart';
import 'package:trilink_mobile/core/widgets/empty_state_widget.dart';
import 'package:trilink_mobile/core/widgets/illustrations.dart';
import 'package:trilink_mobile/core/widgets/error_widget.dart';
import 'package:trilink_mobile/core/widgets/staggered_animation.dart';
import 'package:trilink_mobile/core/widgets/pressable.dart';

import '../../../../core/widgets/shimmer_loading.dart';
import '../../shared/widgets/profile_avatar.dart';
import '../../shared/widgets/student_page_background.dart';
import '../cubit/chat_cubit.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';

class StudentChatScreen extends StatelessWidget {
  const StudentChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ChatCubit(
        sl<StudentChatRepository>(),
        realtime: sl<ChatRealtimeService>(),
      )..loadIfNeeded(),
      child: const _ChatView(),
    );
  }
}

class _ChatView extends StatefulWidget {
  const _ChatView();

  @override
  State<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<_ChatView> {
  String _currentUserId = '';

  @override
  void initState() {
    super.initState();
    _currentUserId = sl<StorageService>().currentUserId;
  }

  void _openConversation(ChatConversationModel conversation) {
    final cubit = context.read<ChatCubit>();
    Navigator.of(context)
        .pushNamed(
          RouteNames.studentChatConversation,
          arguments: {
            'conversationId': conversation.id,
            'title': conversation.title,
          },
        )
        .then((_) => cubit.loadConversations());
  }

  void _showComposeOptions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: const Text('New Group Conversation'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showNewGroupDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_add_alt_rounded),
              title: const Text('New Direct Message'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showNewDmDialog();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showNewGroupDialog() async {
    final nameController = TextEditingController();
    final selected = <String>{};
    
    // Fetch real contacts from API
    List<ChatContactModel> contacts = [];
    try {
      contacts = await sl<StudentChatRepository>().searchUsers('');
    } catch (e) {
      // Fallback to empty list if API fails
      contacts = [];
    }

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Group'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Group name',
                    hintText: 'Enter group name',
                  ),
                ),
                AppSpacing.gapLg,
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Select participants:',
                    style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No contacts available',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  )
                else
                  ...contacts.map((contact) {
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        contact.displayName,
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                      subtitle: contact.role == 'teacher' && contact.subject != null
                          ? Text(
                              contact.subject!,
                              style: Theme.of(ctx).textTheme.bodySmall,
                            )
                          : null,
                      value: selected.contains(contact.id),
                      onChanged: (v) {
                        setDialogState(() {
                          if (v == true) {
                            selected.add(contact.id);
                          } else {
                            selected.remove(contact.id);
                          }
                        });
                      },
                    );
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty || selected.isEmpty) return;
                Navigator.pop(dialogContext);
                final conversation = await context
                    .read<ChatCubit>()
                    .createConversation(
                      title: name,
                      participantIds: [
                        if (_currentUserId.isNotEmpty) _currentUserId,
                        ...selected,
                      ],
                      isGroup: true,
                    );
                if (!mounted || conversation == null) return;
                _openConversation(conversation);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showNewDmDialog() async {
    // Pull real, authorized contacts from the backend (same source the group
    // dialog uses) instead of hardcoded demo ids that don't exist server-side.
    List<ChatContactModel> contacts = [];
    try {
      contacts = await sl<StudentChatRepository>().searchUsers('');
    } catch (_) {
      contacts = [];
    }

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Start Direct Message'),
        children: contacts.isEmpty
            ? [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No contacts available'),
                ),
              ]
            : contacts.map((contact) {
                return SimpleDialogOption(
                  onPressed: () async {
                    Navigator.pop(dialogContext);
                    final conversation = await context
                        .read<ChatCubit>()
                        .createConversation(
                          title: contact.fullName,
                          participantIds: [
                            if (_currentUserId.isNotEmpty) _currentUserId,
                            contact.id,
                          ],
                          isGroup: false,
                        );
                    if (!mounted || conversation == null) return;
                    _openConversation(conversation);
                  },
                  child: Row(
                    children: [
                      ProfileAvatar(
                        radius: 16,
                        fallbackText: contact.fullName,
                      ),
                      AppSpacing.hGapMd,
                      Expanded(child: Text(contact.displayName)),
                    ],
                  ),
                );
              }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 0,
          automaticallyImplyLeading: false,
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Groups'),
              Tab(text: 'Inbox'),
            ],
          ),
        ),
        body: StudentPageBackground(
          child: BlocBuilder<ChatCubit, ChatState>(
            builder: (context, state) {
              final loading =
                  state.status == ChatStatus.initial ||
                  state.status == ChatStatus.loading;
              if (loading) {
                return const Padding(
                  padding: AppSpacing.paddingLg,
                  child: ShimmerList(),
                );
              }
              if (state.status == ChatStatus.error) {
                return AppErrorWidget(
                  message:
                      state.errorMessage ?? 'Unable to load conversations.',
                  onRetry: () => context.read<ChatCubit>().loadConversations(),
                );
              }

              final conversations = state.conversations;
              final groups = conversations.where((c) => c.isGroup).toList();
              final inbox = conversations.where((c) => !c.isGroup).toList();

              return TabBarView(
                children: [
                  BrandedRefreshIndicator(
                    onRefresh: () =>
                        context.read<ChatCubit>().loadConversations(),
                    child: _ChatList(
                      items: groups,
                      onTapItem: _openConversation,
                    ),
                  ),
                  BrandedRefreshIndicator(
                    onRefresh: () =>
                        context.read<ChatCubit>().loadConversations(),
                    child: _ChatList(
                      items: inbox,
                      onTapItem: _openConversation,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Start conversation',
          onPressed: _showComposeOptions,
          child: const Icon(Icons.edit),
        ),
      ),
    );
  }
}

class _ChatList extends StatelessWidget {
  final List<ChatConversationModel> items;
  final ValueChanged<ChatConversationModel> onTapItem;

  const _ChatList({required this.items, required this.onTapItem});

  String _previewText(ChatConversationModel conversation) {
    final msg = conversation.lastMessage;
    if (msg == null) return 'No messages yet';
    return msg.content;
  }

  String _timeLabel(ChatConversationModel conversation) {
    final msg = conversation.lastMessage;
    if (msg == null) return '';
    final diff = DateTime.now().difference(msg.timestamp);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (items.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: const Center(
                child: EmptyStateWidget(
                  illustration: ChatBubblesIllustration(),
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'No conversations yet',
                  subtitle:
                      'Start a conversation with your classmates or teachers.',
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        void openConversation() => onTapItem(item);
        return StaggeredFadeSlide(
          index: index,
          child: Pressable(
            onTap: openConversation,
            enableHaptic: false,
            child: ListTile(
              onTap: null,
              leading: Hero(
                tag: 'chat-avatar-${item.id}',
                child: Material(
                  type: MaterialType.transparency,
                  child: ProfileAvatar(
                    fallbackText: item.title,
                  ),
                ),
              ),
              title: Text(item.title),
              subtitle: Text(
                _previewText(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _timeLabel(item),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  AppSpacing.gapXs,
                  if (item.unreadCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: AppRadius.borderSm,
                      ),
                      child: Text(
                        '${item.unreadCount}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
