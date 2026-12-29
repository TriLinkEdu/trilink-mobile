import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/services/socket_service.dart';
import '../../../../core/database/app_database.dart';

class ParentChildConversationViewScreen extends StatefulWidget {
  final String studentId;
  final String conversationId;
  final String conversationTitle;
  final String childName;

  const ParentChildConversationViewScreen({
    super.key,
    required this.studentId,
    required this.conversationId,
    required this.conversationTitle,
    required this.childName,
  });

  @override
  State<ParentChildConversationViewScreen> createState() =>
      _ParentChildConversationViewScreenState();
}

class _ParentChildConversationViewScreenState
    extends State<ParentChildConversationViewScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _messages = [];
  final ScrollController _scrollController = ScrollController();
  StreamSubscription? _msgSub;
  StreamSubscription? _msgUpdateSub;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    if (widget.conversationId.isNotEmpty) {
      _msgSub = SocketService().messageNewStream.listen(_onMessageEvent);
      _msgUpdateSub = SocketService().messageUpdateStream.listen(
        _onMessageEvent,
      );
      SocketService().joinConversation(widget.conversationId);
    }
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _msgUpdateSub?.cancel();
    if (widget.conversationId.isNotEmpty) {
      SocketService().leaveConversation(widget.conversationId);
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _onMessageEvent(Map<String, dynamic> event) {
    final conversationId = event['conversationId'] as String?;
    if (conversationId != widget.conversationId) return;

    final payload = event['message'];
    final Map<String, dynamic> raw = payload is Map
        ? Map<String, dynamic>.from(payload)
        : Map<String, dynamic>.from(event);

    raw['conversationId'] = raw['conversationId'] ?? conversationId;

    final messageId = raw['id']?.toString() ?? '';
    if (messageId.isEmpty) return;

    final idx = _messages.indexWhere((m) => m['id']?.toString() == messageId);
    if (idx != -1) {
      setState(() => _messages[idx] = raw);
      return;
    }

    setState(() => _messages.add(raw));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // 1. Show SQLite cache immediately
    if (widget.conversationId.isNotEmpty) {
      try {
        final cached = await AppDatabase.instance.getCachedMessages(
          widget.conversationId,
          limit: 100,
        );
        if (cached.isNotEmpty && mounted) {
          setState(() {
            _messages = cached;
            _loading = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollController.hasClients) {
              _scrollController.jumpTo(
                _scrollController.position.maxScrollExtent,
              );
            }
          });
        }
      } catch (_) {}
    }

    // 2. Fetch fresh from network
    try {
      final response = await ApiService().getChildConversationMessages(
        widget.studentId,
        widget.conversationId,
        limit: 100,
      );

      if (!mounted) return;

      final messages = (response['messages'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList()
          .reversed // backend returns DESC (newest first) — reverse for display
          .toList();

      // Persist to SQLite
      if (widget.conversationId.isNotEmpty) {
        await AppDatabase.instance.upsertMessages(
          widget.conversationId,
          messages,
        );
      }

      if (!mounted) return;
      setState(() {
        _messages = messages;
        _loading = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appBarColor = Color.alphaBlend(
      AppColors.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.18 : 0.07,
      ),
      theme.colorScheme.surface,
    );
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: appBarColor,
        elevation: 0,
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.conversationTitle,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            Text(
              '${widget.childName}\'s conversation',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildError();
    }

    if (_messages.isEmpty) {
      return _buildEmptyState();
    }

    // Group messages by date
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final msg in _messages) {
      final date = _getDateLabel(msg['createdAt'] as String? ?? '');
      grouped.putIfAbsent(date, () => []).add(msg);
    }

    final widgets = <Widget>[];

    // Add info banner
    widgets.add(
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.amber.shade700, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'You are viewing ${widget.childName}\'s conversation in read-only mode.',
                style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
              ),
            ),
          ],
        ),
      ),
    );

    // Add messages grouped by date
    for (final entry in grouped.entries) {
      widgets.add(_buildDateDivider(entry.key));
      for (final msg in entry.value) {
        widgets.add(_buildMessageBubble(msg));
      }
    }

    return RefreshIndicator(
      onRefresh: _loadMessages,
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 16),
        children: widgets,
      ),
    );
  }

  Widget _buildDateDivider(String date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Divider(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              date,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Divider(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> message) {
    final senderId = message['senderId'] as String? ?? '';
    final text = message['text'] as String? ?? '';
    final createdAt = message['createdAt'] as String? ?? '';

    final isChild = senderId == widget.studentId;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: isChild
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isChild) ...[
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.secondary.withValues(alpha: 0.2),
              child: Icon(Icons.person, size: 18, color: AppColors.secondary),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isChild
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isChild
                        ? AppColors.primary
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isChild ? 16 : 4),
                      bottomRight: Radius.circular(isChild ? 4 : 16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 14,
                      color: isChild
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                      height: 1.4,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                  child: Text(
                    _formatTime(createdAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isChild) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary.withValues(alpha: 0.2),
              child: Text(
                widget.childName.isNotEmpty
                    ? widget.childName[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to load messages',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadMessages,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'No messages',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'This conversation has no messages yet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _getDateLabel(String iso) {
    try {
      final d = DateTime.parse(iso);
      final now = DateTime.now();
      final diff = now.difference(d);

      if (diff.inDays == 0) {
        return 'Today';
      } else if (diff.inDays == 1) {
        return 'Yesterday';
      } else {
        return '${d.month}/${d.day}/${d.year}';
      }
    } catch (_) {
      return 'Today';
    }
  }

  String _formatTime(String iso) {
    try {
      final d = DateTime.parse(iso);
      final hour = d.hour.toString().padLeft(2, '0');
      final minute = d.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return '';
    }
  }
}
