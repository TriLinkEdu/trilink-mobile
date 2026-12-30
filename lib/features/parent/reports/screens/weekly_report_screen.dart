import 'package:flutter/material.dart';
import '../../../../core/routes/route_names.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../core/database/app_database.dart';
import '../../../shared/widgets/role_page_background.dart';

class WeeklyReportScreen extends StatefulWidget {
  final String? childStudentId;
  final String childName;

  const WeeklyReportScreen({
    super.key,
    this.childStudentId,
    this.childName = '',
  });

  @override
  State<WeeklyReportScreen> createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends State<WeeklyReportScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _loading = true;
  String? _error;

  // Backend returns { weekFrom, weekThrough, generatedAt, children: [...] }
  Map<String, dynamic> _summary = {};

  // The child entry we care about
  Map<String, dynamic> _childData = {};

  // AI weekly mastery summary
  Map<String, dynamic>? _aiSummary;
  Map<String, dynamic>? _aiEngagement;
  bool _loadingAi = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final cacheKey = widget.childStudentId ?? 'default';

    // 1. Show SQLite cache immediately
    try {
      final cached = await AppDatabase.instance.getCachedWeeklyReport(cacheKey);
      if (cached != null && mounted) {
        final children = (cached['children'] as List<dynamic>?) ?? [];
        Map<String, dynamic> child = {};
        if (children.isNotEmpty) {
          child =
              (widget.childStudentId != null
                      ? children.firstWhere(
                          (c) =>
                              (c as Map)['studentId'] == widget.childStudentId,
                          orElse: () => children.first,
                        )
                      : children.first)
                  as Map<String, dynamic>;
        }
        setState(() {
          _summary = cached;
          _childData = child;
          _loading = false;
        });
        // Check freshness — 2 h TTL for weekly report
        final cachedAt = await AppDatabase.instance.weeklyReportCachedAt(
          cacheKey,
        );
        if (cachedAt != null &&
            DateTime.now().difference(cachedAt).inHours < 2) {
          final sid = widget.childStudentId ?? (child['studentId'] as String?);
          if (sid != null && sid.isNotEmpty) {
            _loadAiSummary(sid);
            _loadAiEngagement(sid);
          }
          return;
        }
      }
    } catch (_) {}

    // 2. Fetch fresh from network
    try {
      // GET /reports/parent/weekly-summary?childStudentId=...
      final data = await ApiService().getWeeklyParentSummary(
        childStudentId: widget.childStudentId,
      );
      if (!mounted) return;

      // Persist to SQLite
      await AppDatabase.instance.upsertWeeklyReport(cacheKey, data);

      final children = (data['children'] as List<dynamic>?) ?? [];

      // Pick the matching child or first one
      Map<String, dynamic> child = {};
      if (children.isNotEmpty) {
        if (widget.childStudentId != null) {
          child =
              (children.firstWhere(
                    (c) => (c as Map)['studentId'] == widget.childStudentId,
                    orElse: () => children.first,
                  )
                  as Map<String, dynamic>);
        } else {
          child = children.first as Map<String, dynamic>;
        }
      }

      setState(() {
        _summary = data;
        _childData = child;
        _loading = false;
      });

      // Fire AI calls in background (non-blocking)
      final sid = widget.childStudentId ?? (child['studentId'] as String?);
      if (sid != null && sid.isNotEmpty) {
        _loadAiSummary(sid);
        _loadAiEngagement(sid);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _loadAiSummary(String studentId) async {
    if (!mounted) return;
    setState(() => _loadingAi = true);
    try {
      final ai = await ApiService().getAiWeeklySummary(studentId);
      if (!mounted) return;
      // Ignore stub / not-configured responses
      final mastery = ai['overall_mastery'];
      final summary = ai['summary'] as String?;
      if (mastery != null || (summary != null && summary.isNotEmpty)) {
        setState(() {
          _aiSummary = ai;
          _loadingAi = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingAi = false);
  }

  Future<void> _loadAiEngagement(String studentId) async {
    try {
      final eng = await ApiService().getAiEngagement(studentId);
      if (!mounted) return;
      // Only store if backend returned real data
      final sessions = eng['total_sessions'] as int? ?? 0;
      final assessments = eng['total_assessments'] as int? ?? 0;
      if (sessions > 0 || assessments > 0) {
        setState(() => _aiEngagement = eng);
      }
    } catch (_) {}
  }

  String get _displayName {
    if (widget.childName.isNotEmpty) return widget.childName;
    return _childData['name'] as String? ?? 'Student';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            color: theme.colorScheme.onSurface,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Weekly Report',
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.compare_arrows,
              color: theme.colorScheme.onSurface,
            ),
            tooltip: 'Compare periods',
            onPressed: () =>
                Navigator.pushNamed(context, RouteNames.parentReportComparison),
          ),
        ],
        bottom: _loading
            ? null
            : TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(
                    icon: Icon(Icons.summarize_outlined, size: 18),
                    text: 'Summary',
                  ),
                  Tab(
                    icon: Icon(Icons.assignment_outlined, size: 18),
                    text: 'Assessments',
                  ),
                  Tab(
                    icon: Icon(Icons.auto_awesome_outlined, size: 18),
                    text: 'AI Insights',
                  ),
                ],
              ),
      ),
      body: RolePageBackground(
        flavor: RoleThemeFlavor.parent,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SkeletonListTiles(count: 5, showAvatar: false),
              )
            : _error != null
            ? _buildError()
            : TabBarView(
                controller: _tabController,
                children: [
                  // Tab 0: Summary
                  RefreshIndicator(
                    onRefresh: _loadData,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildWeekHeader(),
                          const SizedBox(height: 16),
                          _buildAttendanceCard(),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                  // Tab 1: Assessments
                  RefreshIndicator(
                    onRefresh: _loadData,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildExamsCard(),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                  // Tab 2: AI Insights
                  RefreshIndicator(
                    onRefresh: _loadData,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildAiMasteryCard(),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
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
              Icons.wifi_off_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh, size: 16),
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

  Widget _buildWeekHeader() {
    final weekFrom = _summary['weekFrom'] as String? ?? '';
    final weekThrough = _summary['weekThrough'] as String? ?? '';
    final initials = _displayName
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.primary.withValues(alpha: 0.12),
            child: Text(
              initials,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                if (weekFrom.isNotEmpty && weekThrough.isNotEmpty)
                  Text(
                    '${_formatDate(weekFrom)} – ${_formatDate(weekThrough)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'This Week',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard() {
    final att = _childData['attendanceThisWeek'] as Map<String, dynamic>? ?? {};
    final total = att['totalMarks'] as int? ?? 0;
    final byStatus = att['byStatus'] as Map<String, dynamic>? ?? {};
    final present = byStatus['present'] as int? ?? 0;
    final late = byStatus['late'] as int? ?? 0;
    final absent = byStatus['absent'] as int? ?? 0;
    final rate = att['presentOrLateRate'] as num?;
    final ratePct = rate != null ? rate * 100 : null;

    final rateColor = ratePct == null
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : ratePct >= 80
        ? AppColors.success
        : ratePct >= 60
        ? AppColors.warning
        : AppColors.error;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.event_available_outlined,
                  color: AppColors.secondary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Attendance This Week',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (total == 0)
            Center(
              child: Text(
                'No attendance data this week',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        ratePct != null
                            ? '${ratePct.toStringAsFixed(0)}%'
                            : '--',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: rateColor,
                        ),
                      ),
                      Text(
                        'Rate',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildAttStat('Present', present, AppColors.success),
                _buildAttStat('Late', late, AppColors.warning),
                _buildAttStat('Absent', absent, AppColors.error),
              ],
            ),
            const SizedBox(height: 12),
            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: total > 0 ? (present + late) / total : 0,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerLow,
                valueColor: AlwaysStoppedAnimation(rateColor),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$total sessions recorded this week',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAttStat(String label, int count, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExamsCard() {
    // Use new assessments fields (all types), fall back to legacy exams-only
    final assessments =
        (_childData['assessments'] as List<dynamic>? ??
                _childData['exams'] as List<dynamic>? ??
                [])
            .cast<Map<String, dynamic>>();
    final count =
        _childData['assessmentsReleasedThisWeek'] as int? ??
        _childData['examsReleasedThisWeek'] as int? ??
        0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  color: AppColors.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Assessments This Week',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count released',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (assessments.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No assessments released this week',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            ...assessments.map((item) {
              final title = item['title'] as String? ?? 'Assessment';
              final type = item['type'] as String? ?? '';
              final score = item['score'] as num?;
              final maxScore = item['maxScore'] as num?;
              final percent = item['percent'] as num?;
              final releasedAt = item['releasedAt'] as String? ?? '';
              final displayScore = percent != null
                  ? '${percent.toStringAsFixed(0)}%'
                  : score != null && maxScore != null
                  ? '${score.toStringAsFixed(0)}/${maxScore.toStringAsFixed(0)}'
                  : score?.toStringAsFixed(0);
              final scoreNum =
                  percent ??
                  (score != null && maxScore != null && maxScore > 0
                      ? (score / maxScore) * 100
                      : score);
              final scoreColor = scoreNum == null
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : scoreNum >= 80
                  ? AppColors.success
                  : scoreNum >= 60
                  ? AppColors.warning
                  : AppColors.error;
              final typeLabel = type == 'exam'
                  ? 'Exam'
                  : type == 'assignment'
                  ? 'Assignment'
                  : type == 'quiz'
                  ? 'Quiz'
                  : type == 'project'
                  ? 'Project'
                  : type.isNotEmpty
                  ? type[0].toUpperCase() + type.substring(1)
                  : '';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (typeLabel.isNotEmpty) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    typeLabel,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (releasedAt.isNotEmpty)
                                Text(
                                  _formatDate(releasedAt),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (displayScore != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scoreColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          displayScore,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: scoreColor,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAiMasteryCard() {
    // While loading, show nothing (non-blocking — card appears when ready)
    if (_loadingAi) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).shadowColor.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading AI insights…',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    // If no data (AI not configured or no mastery data yet), hide card silently
    if (_aiSummary == null) return const SizedBox.shrink();

    final ai = _aiSummary!;
    final overallMastery = ai['overall_mastery'] as num?;
    final topicsMastered = ai['topics_mastered'] as int? ?? 0;
    final topicsAssessed = ai['topics_assessed'] as int? ?? 0;
    final activeThisWeek = ai['active_topics_this_week'] as int? ?? 0;
    final aiText = ai['summary'] as String?;
    final subjects = (ai['subjects'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    final masteryPct = overallMastery != null
        ? (overallMastery * 100).clamp(0, 100)
        : null;
    final masteryColor = masteryPct == null
        ? AppColors.primary
        : masteryPct >= 70
        ? AppColors.success
        : masteryPct >= 50
        ? AppColors.warning
        : AppColors.error;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: AppColors.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AI Learning Insights',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (masteryPct != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: masteryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${masteryPct.toStringAsFixed(0)}% mastery',
                    style: TextStyle(
                      fontSize: 11,
                      color: masteryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Metric chips row
          Row(
            children: [
              _aiChip(
                Icons.check_circle_outline,
                '$topicsMastered mastered',
                AppColors.success,
              ),
              const SizedBox(width: 8),
              _aiChip(
                Icons.quiz_outlined,
                '$topicsAssessed assessed',
                AppColors.primary,
              ),
              const SizedBox(width: 8),
              _aiChip(
                Icons.bolt_outlined,
                '$activeThisWeek active',
                AppColors.warning,
              ),
            ],
          ),
          // Engagement metrics row (from /analytics/engagement/:studentId)
          if (_aiEngagement != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _aiChip(
                  Icons.chat_bubble_outline,
                  '${_aiEngagement!['total_sessions'] ?? 0} sessions',
                  AppColors.primary,
                ),
                const SizedBox(width: 8),
                _aiChip(
                  Icons.timer_outlined,
                  '${_aiEngagement!['total_study_minutes'] ?? 0} mins',
                  AppColors.warning,
                ),
                if ((_aiEngagement!['average_mastery'] as num?) != null) ...[
                  const SizedBox(width: 8),
                  _aiChip(
                    Icons.trending_up,
                    '${(((_aiEngagement!['average_mastery'] as num) * 100)).toStringAsFixed(0)}% avg',
                    AppColors.success,
                  ),
                ],
              ],
            ),
          ],
          // Subject breakdown
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...subjects.take(3).map((s) {
              final subj = s['subject'] as String? ?? '';
              final avg = s['avg_mastery'] as num? ?? 0;
              final pct = (avg * 100).clamp(0.0, 100.0);
              final c = pct >= 70
                  ? AppColors.success
                  : pct >= 50
                  ? AppColors.warning
                  : AppColors.error;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        subj,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 80,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct / 100,
                          minHeight: 5,
                          backgroundColor: c.withValues(alpha: 0.12),
                          valueColor: AlwaysStoppedAnimation<Color>(c),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${pct.toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 11,
                        color: c,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          // AI-generated text summary
          if (aiText != null && aiText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      aiText,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurface,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _aiChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String iso) {
    try {
      final d = DateTime.parse(iso);
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[d.month - 1]} ${d.day}';
    } catch (_) {
      return iso;
    }
  }
}
