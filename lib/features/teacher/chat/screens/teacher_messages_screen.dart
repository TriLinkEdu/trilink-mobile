import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/models/conversation_summary.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/services/socket_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../features/auth/services/auth_service.dart';
import '../../../../core/database/app_database.dart';
import 'create_group_screen.dart';
import 'teacher_chat_conversation_screen.dart';

class TeacherMessagesScreen extends StatefulWidget {
  const TeacherMessagesScreen({super.key});

  @override
  State<TeacherMessagesScreen> createState() => _TeacherMessagesScreenState();
}

class _TeacherMessagesScreenState extends State<TeacherMessagesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  bool _loading = true;
  String? _error;
  List<ConversationSummary> _conversations = [];
  String _searchQuery = '';

  // Presence map: userId → isOnline
  final Map<String, bool> _presenceMap = {};

  // Real-time stream subscriptions
  StreamSubscription? _msgNewSub;
  StreamSubscription? _convUpdateSub;
  StreamSubscription? _presenceSub;

  // Track the currently open conversation so we don't badge it
  String? _openConversationId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadData();

    // Subscribe to real-time events
    _msgNewSub = SocketService().messageNewStream.listen(_onMessageNew);
    _convUpdateSub = SocketService().conversationUpdateStream.listen(
      _onConversationUpdate,
    );
    _presenceSub = SocketService().presenceUpdateStream.listen(
      _onPresenceUpdate,
    );

    // Announce presence
    SocketService().setPresence('online');
  }

  @override
  void dispose() {
    _msgNewSub?.cancel();
    _convUpdateSub?.cancel();
    _presenceSub?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ── Real-time handlers ────────────────────────────────────────────────────

  void _onMessageNew(Map<String, dynamic> event) {
    final conversationId = event['conversationId'] as String?;
    if (conversationId == null) return;
    // Only badge if this conversation is not currently open
    if (conversationId == _openConversationId) return;

    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;

    setState(() {
      _conversations[idx] = _conversations[idx].copyWith(
        unreadCount: _conversations[idx].unreadCount + 1,
        lastMessageText:
            event['text'] as String? ?? _conversations[idx].lastMessageText,
        lastMessageAt:
            event['createdAt'] as String? ?? _conversations[idx].lastMessageAt,
      );
    });
  }

  void _onConversationUpdate(Map<String, dynamic> event) {
    final conversationId = event['id'] as String?;
    if (conversationId == null) return;

    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;

    setState(() {
      _conversations[idx] = ConversationSummary.fromJson({
        ..._conversations[idx].toJson(),
        ...event,
      });
    });
  }

  void _onPresenceUpdate(Map<String, dynamic> event) {
    final userId = event['userId'] as String?;
    final isOnline = event['isOnline'] as bool? ?? false;
    if (userId == null) return;

    setState(() {
      _presenceMap[userId] = isOnline;
    });
  }

  // ── Data loading ──────────────────────────────────────────────────────────

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final raw = await ApiService().getConversations();
      if (!mounted) return;
      setState(() {
        _conversations = raw
            .map((c) => ConversationSummary.fromJson(c as Map<String, dynamic>))
            .toList();
        _loading = false;
      });

      for (final conversation in _conversations) {
        SocketService().joinConversation(conversation.id);
      }

      // Pre-cache recent messages for all conversations in background
      _prefetchMessages(_conversations.map((c) => c.id).toList());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  void _prefetchMessages(List<String> conversationIds) {
    for (final cid in conversationIds) {
      AppDatabase.instance.getCachedMessages(cid, limit: 1).then((existing) {
        if (existing.isNotEmpty) return;
        ApiService()
            .getConversationMessagesPaginated(cid, limit: 50)
            .then((result) {
              AppDatabase.instance.upsertMessages(
                cid,
                result.messages.whereType<Map<String, dynamic>>().toList(),
              );
            })
            .catchError((_) {});
      });
    }
  }

  // ── Filtering / categorisation ────────────────────────────────────────────

  List<ConversationSummary> get _filteredConversations {
    if (_searchQuery.isEmpty) return _conversations;
    return _conversations.where((c) {
      return c.title.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  List<ConversationSummary> _getConversationsByType(String type) {
    final filtered = _filteredConversations;

    // Helper: get all user roles from a conversation's member/participant data
    List<String> memberRoles(ConversationSummary c) {
      final all = [...c.participants, ...c.members];
      return all.map((m) => m.role.toLowerCase()).toList();
    }

    switch (type) {
      case 'recent':
        final sorted = List<ConversationSummary>.from(filtered);
        sorted.sort((a, b) {
          final aTime = a.lastMessageAt ?? '';
          final bTime = b.lastMessageAt ?? '';
          return bTime.compareTo(aTime);
        });
        return sorted;

      case 'student':
        return filtered.where((c) {
          if (c.type != 'direct') return false;
          final roles = memberRoles(c);
          // Has a student role member
          if (roles.contains('student')) return true;
          // No parent/admin role — default direct chats go to Students
          if (!roles.contains('parent') &&
              !roles.contains('admin') &&
              !roles.contains('superadmin')) {
            return true;
          }
          return false;
        }).toList();

      case 'parent':
        return filtered.where((c) {
          if (c.type != 'direct') return false;
          final roles = memberRoles(c);
          return roles.contains('parent');
        }).toList();

      case 'admin':
        return filtered.where((c) {
          if (c.type != 'direct') return false;
          final roles = memberRoles(c);
          return roles.contains('admin') || roles.contains('superadmin');
        }).toList();

      case 'group':
        return filtered.where((c) => c.type == 'group').toList();

      default:
        return [];
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _timeAgo(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      return '${date.month}/${date.day}';
    } catch (_) {
      return dateStr;
    }
  }

  String _badgeLabel(int count) {
    if (count <= 0) return '';
    if (count > 99) return '99+';
    return count.toString();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSearchBar(),
            const SizedBox(height: 12),
            _buildTabBar(),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildChatList('recent'),
                  _buildChatList('student'),
                  _buildChatList('parent'),
                  _buildChatList('admin'),
                  _buildChatList('group'),
                  _buildUsersTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
          );
          _loadData();
        },
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.edit, color: Colors.white),
      ),
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    final user = AuthService().currentUser;
    final initials = user != null
        ? '${user.firstName.isNotEmpty ? user.firstName[0] : ''}${user.lastName.isNotEmpty ? user.lastName[0] : ''}'
              .toUpperCase()
        : '?';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              color: theme.colorScheme.onSurface,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              'Messages',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              initials,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicator: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(10),
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          labelColor: Colors.white,
          unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            tabs: [
            _buildTab(Icons.access_time_outlined, 'Recent'),
            _buildTab(Icons.school_outlined, 'Students'),
            _buildTab(Icons.people_outline, 'Parents'),
            _buildTab(Icons.admin_panel_settings_outlined, 'Admin'),
            _buildTab(Icons.group_outlined, 'Groups'),
            _buildTab(Icons.account_tree_outlined, 'Users'),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          decoration: InputDecoration(
            hintText: 'Search students, parents, or groups...',
            hintStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
            ),
            prefixIcon: Icon(
              Icons.search,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildTab(IconData icon, String label) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 18), const SizedBox(width: 6), Text(label)],
      ),
    );
  }

  // Wrapper so TabBarView can call into the Users tab widget
  Widget _buildUsersTab() => _UsersTab(onChatInitiated: _onUsersChatInitiated);

  void _onUsersChatInitiated() {
    _loadData();
    if (_tabController.index != 0) {
      _tabController.animateTo(0);
    }
  }

  Widget _buildChatList(String type) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: AppColors.error)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final threads = _getConversationsByType(type);
    if (threads.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          children: [
            SizedBox(
              height: 200,
              child: Center(
                child: Text(
                  'No conversations yet',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: threads.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: _buildSectionLabel('CONVERSATIONS'),
            );
          }
          final summary = threads[index - 1];
          return _buildConversationTile(summary);
        },
      ),
    );
  }

  Widget _buildConversationTile(ConversationSummary summary) {
    final isGroup = summary.type == 'group';
    final currentUserId = AuthService().currentUser?.id ?? '';
    final displayName = summary.displayTitle(currentUserId);
    final members = summary.members.isNotEmpty
        ? summary.members
        : summary.participants;

    // Determine participant ID for presence (first non-self member in direct)
    String? participantId;
    if (!isGroup && members.isNotEmpty) {
      participantId = members.first.id;
    }

    final isOnline =
        participantId != null && (_presenceMap[participantId] == true);
    final unread = summary.unreadCount;
    final badge = _badgeLabel(unread);

    return GestureDetector(
      onTap: () async {
        // Mark as open so new messages don't badge this conversation
        setState(() => _openConversationId = summary.id);

        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TeacherChatConversationScreen(
              threadName: displayName,
              conversationId: summary.id,
            ),
          ),
        );

        // Reset unread count and clear open conversation tracker
        final idx = _conversations.indexWhere((c) => c.id == summary.id);
        if (idx != -1 && mounted) {
          setState(() {
            _conversations[idx] = _conversations[idx].copyWith(unreadCount: 0);
            _openConversationId = null;
          });
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // Avatar with optional online dot
            Stack(
              children: [
                _buildAvatar(summary, members, isGroup),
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
                        border: Border.all(
                          color: Theme.of(context).colorScheme.surface,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          displayName,
                          style: TextStyle(
                            fontWeight: unread > 0
                                ? FontWeight.w700
                                : FontWeight.w600,
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _timeAgo(summary.lastMessageAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          summary.lastMessageText ?? '',
                          style: TextStyle(
                            fontSize: 13,
                            color: unread > 0
                                ? Theme.of(context).colorScheme.onSurface
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            fontWeight: unread > 0
                                ? FontWeight.w500
                                : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      if (badge.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(
    ConversationSummary summary,
    List<ConversationMember> members,
    bool isGroup,
  ) {
    if (isGroup) {
      return CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        child: Icon(Icons.group, color: AppColors.primary, size: 22),
      );
    }

    // Direct conversation — try to show profile image
    final firstMember = members.isNotEmpty ? members.first : null;
    final imageFileId = firstMember?.profileImageFileId;

    if (imageFileId != null && imageFileId.isNotEmpty) {
      final imageUrl =
          '${ApiConstants.fileBaseUrl}/files/$imageFileId/download';
      return CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
        backgroundImage: NetworkImage(imageUrl),
        onBackgroundImageError: (_, __) {},
        child: null,
      );
    }

    // Fallback: initials avatar
    final initials = firstMember != null
        ? '${firstMember.firstName.isNotEmpty ? firstMember.firstName[0] : ''}${firstMember.lastName.isNotEmpty ? firstMember.lastName[0] : ''}'
              .toUpperCase()
        : '?';

    return CircleAvatar(
      radius: 24,
      backgroundColor: AppColors.primary.withValues(alpha: 0.15),
      child: Text(
        initials,
        style: TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        letterSpacing: 0.8,
      ),
    );
  }
}

// Users tab: class list → students → parents with quick message actions
class _UsersTab extends StatefulWidget {
  final VoidCallback? onChatInitiated;

  const _UsersTab({this.onChatInitiated});

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _classes = [];
  final Map<String, List<Map<String, dynamic>>> _studentsByClass = {};
  final Map<String, List<dynamic>> _parentsByStudent = {};

  String _className(Map<String, dynamic> offering) {
    final displayName = offering['displayName'] as String?;
    if (displayName != null && displayName.isNotEmpty) return displayName;
    return (offering['subjectName'] ?? offering['subject']?['name'] ?? 'Class')
        .toString();
  }

  String _classPeriod(Map<String, dynamic> offering) {
    final gradeName =
        (offering['gradeName'] ?? offering['grade']?['name'] ?? '').toString();
    final sectionName =
        (offering['sectionName'] ?? offering['section']?['name'] ?? '')
            .toString();
    if (gradeName.isEmpty && sectionName.isEmpty) return '';
    if (sectionName.isEmpty) return gradeName;
    if (gradeName.isEmpty) return sectionName;
    return '$gradeName - $sectionName';
  }

  Color _classColor(int index) {
    const colors = [
      Colors.green,
      Colors.blue,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.red,
    ];
    return colors[index % colors.length];
  }

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final year = await ApiService().getActiveAcademicYear();
      final yearId = (year['id'] ?? (year['data'] as Map?)?['id']) as String? ?? '';
      if (yearId.isEmpty) {
        throw Exception('Active academic year is missing id');
      }
      final offerings = await ApiService().getMyClassOfferings(yearId);
      if (!mounted) return;
      setState(() {
        _classes = offerings.whereType<Map<String, dynamic>>().toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _ensureClassStudents(String classId) async {
    if (_studentsByClass.containsKey(classId)) return;
    try {
      final res = await ApiService().getClassStudents(classId);
      final students = (res['students'] as List?) ?? [];
      if (!mounted) return;
      setState(() => _studentsByClass[classId] = students.whereType<Map<String, dynamic>>().toList());
    } catch (_) {
      if (!mounted) return;
      setState(() => _studentsByClass[classId] = []);
    }
  }

  Future<void> _ensureParents(String studentId) async {
    if (_parentsByStudent.containsKey(studentId)) return;
    try {
      final res = await ApiService().getParentsForStudent(studentId);
      if (!mounted) return;
      setState(() => _parentsByStudent[studentId] = res);
    } catch (_) {
      if (!mounted) return;
      setState(() => _parentsByStudent[studentId] = []);
    }
  }

  Future<void> _startChatWithUser(String userId, String displayName) async {
    try {
      final conv = await ApiService().initiateDirectChat(userId);
      final convMap = conv['conversation'] as Map<String, dynamic>?;
      final dataMap = conv['data'] as Map<String, dynamic>?;
      final dataConversation =
          dataMap?['conversation'] as Map<String, dynamic>?;
      final convId =
          (conv['id'] ??
                  convMap?['id'] ??
                  dataMap?['id'] ??
                  dataConversation?['id'])
              ?.toString();
      if (convId == null) return;
      widget.onChatInitiated?.call();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TeacherChatConversationScreen(
            threadName: displayName,
            conversationId: convId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(e, fallback: 'Could not start chat'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!));

    return RefreshIndicator(
      onRefresh: _loadClasses,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _classes.length,
        itemBuilder: (context, idx) {
          final c = _classes[idx];
          final cid =
              (c['classOfferingId'] ?? c['id'] ?? '').toString();
          final title = _className(c);
          final period = _classPeriod(c);
          final accent = _classColor(idx);
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              onExpansionChanged: (open) {
                if (open) _ensureClassStudents(cid);
              },
              leading: CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.15),
                child: Icon(Icons.class_outlined, color: accent, size: 20),
              ),
              title: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: period.isEmpty
                  ? null
                  : Text(
                      period,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
              children: [
                if ((_studentsByClass[cid] ?? []).isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'No students found',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                else
                  ...(_studentsByClass[cid] ?? []).map((s) {
                    final sid = (s['studentId'] ?? s['id'] ?? '').toString();
                    final name =
                        '${s['firstName'] ?? ''} ${s['lastName'] ?? ''}'.trim();
                    return Column(
                      children: [
                        ListTile(
                          title: Text(name.isEmpty ? 'Student' : name),
                          subtitle: Text(s['studentNumber']?.toString() ?? ''),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.chat_bubble_outline),
                                onPressed: sid.isEmpty
                                    ? null
                                    : () => _startChatWithUser(sid, name),
                                tooltip: 'Message student',
                              ),
                              IconButton(
                                icon: const Icon(Icons.people_outline),
                                onPressed: sid.isEmpty
                                    ? null
                                    : () async {
                                        await _ensureParents(sid);
                                          if (!context.mounted) return;
                                        showModalBottomSheet(
                                          context: context,
                                          builder: (_) {
                                            final parents =
                                                _parentsByStudent[sid] ?? [];
                                            return SafeArea(
                                              child: ListView(
                                                padding:
                                                    const EdgeInsets.all(12),
                                                children: parents.isEmpty
                                                    ? [
                                                        const ListTile(
                                                          title: Text(
                                                            'No parents linked',
                                                          ),
                                                        ),
                                                      ]
                                                    : [
                                                        ...parents.map<Widget>((p) {
                                                            final parent =
                                                                p['parent'] ?? p;
                                                            final pid =
                                                                (parent['id']
                                                                        as String?) ??
                                                                    '';
                                                            final pname =
                                                                '${parent['firstName'] ?? ''} ${parent['lastName'] ?? ''}'
                                                                    .trim();
                                                            final phone =
                                                                parent['phone'] ??
                                                                    '';
                                                            return ListTile(
                                                              title: Text(
                                                                pname.isEmpty
                                                                    ? 'Parent'
                                                                    : pname,
                                                              ),
                                                              subtitle: Text(
                                                                p['relationship'] ??
                                                                    phone ??
                                                                    '',
                                                              ),
                                                              trailing:
                                                                  IconButton(
                                                                icon:
                                                                    const Icon(
                                                                  Icons.chat,
                                                                ),
                                                                onPressed: pid
                                                                        .isEmpty
                                                                    ? null
                                                                    : () {
                                                                        Navigator.pop(
                                                                          context,
                                                                        );
                                                                        _startChatWithUser(
                                                                          pid,
                                                                          pname,
                                                                        );
                                                                      },
                                                              ),
                                                            );
                                                          }),
                                                      ],
                                              ),
                                            );
                                          },
                                        );
                                      },
                                tooltip: 'Parents',
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                      ],
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}
