import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/routes/route_names.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../shared/widgets/role_page_background.dart';

/// Parent → per-term report card for a child
/// (`GET /report-cards/student/:studentId/term/:termId`).
///
/// Includes a term picker plus a button to open the yearly transcript view.
class ParentReportCardScreen extends StatefulWidget {
  final String studentId;
  final String? childName;
  const ParentReportCardScreen({
    super.key,
    required this.studentId,
    this.childName,
  });

  @override
  State<ParentReportCardScreen> createState() => _ParentReportCardScreenState();
}

class _ParentReportCardScreenState extends State<ParentReportCardScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _terms = const [];
  String? _termId;
  String? _academicYearId;
  Map<String, dynamic> _data = const {};

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final year = await ApiService().getActiveAcademicYear();
      _academicYearId =
          (year['id'] ?? (year['data'] as Map?)?['id']) as String?;
      final terms = (_academicYearId == null || _academicYearId!.isEmpty)
          ? <dynamic>[]
          : await ApiService().getAcademicYearTerms(_academicYearId!);
      _terms = terms.whereType<Map<String, dynamic>>().toList();
      _termId = _terms.isNotEmpty ? _terms.first['id'] as String? : null;
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    if (_termId == null) {
      setState(() {
        _data = {};
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService().getStudentTermReportCard(
        widget.studentId,
        _termId!,
      );
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjects = ((_data['subjects'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final attendance = (_data['attendance'] as Map?) ?? const {};
    final remark = (_data['homeroomRemark'] as Map?) ?? const {};

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.childName?.isNotEmpty == true
              ? 'Report — ${widget.childName}'
              : 'Report card',
        ),
        actions: [
          if ((_academicYearId ?? '').isNotEmpty)
            IconButton(
              tooltip: 'Yearly transcript',
              onPressed: () => Navigator.pushNamed(
                context,
                RouteNames.parentYearlyReportCard,
                arguments: <String, String>{
                  'studentId': widget.studentId,
                  'academicYearId': _academicYearId!,
                  if (widget.childName != null) 'childName': widget.childName!,
                },
              ),
              icon: const Icon(Icons.summarize),
            ),
        ],
      ),
      body: RolePageBackground(
        flavor: RoleThemeFlavor.parent,
        child: Column(
          children: [
            if (_terms.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButtonFormField<String>(
                      initialValue: _termId,
                      decoration: InputDecoration(
                        labelText: 'Select Term',
                        border: InputBorder.none,
                        prefixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        isDense: true,
                      ),
                      items: _terms
                          .map(
                            (t) => DropdownMenuItem(
                              value: t['id'] as String?,
                              child: Text(t['name'] as String? ?? 'Term'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() => _termId = v);
                        _load();
                      },
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: SkeletonListTiles(count: 6, showAvatar: false),
                    )
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              size: 48,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _load,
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
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        children: [
                          _buildOverallCard(theme, attendance),
                          const SizedBox(height: 16),
                          if (subjects.isNotEmpty)
                            ...subjects.map(_subjectCard),
                          if (subjects.isEmpty)
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 32,
                                ),
                                child: Text(
                                  'No subject data for this term.',
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          if (remark.isNotEmpty)
                            _buildRemarkCard(theme, remark),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverallCard(ThemeData theme, Map attendance) {
    final pctRaw = _data['overallPercent'];
    final pct = pctRaw is num ? pctRaw.toDouble() : null;
    final letter = _data['overallLetterGrade']?.toString() ?? '-';
    final attPct = attendance['attendancePercent'];
    final present = attendance['present'] ?? 0;
    final total = attendance['total'] ?? 0;

    Color scoreColor = theme.colorScheme.onSurface;
    if (pct != null) {
      if (pct >= 80) {
        scoreColor = AppColors.success;
      } else if (pct >= 60)
        scoreColor = AppColors.warning;
      else
        scoreColor = AppColors.error;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Overall Performance',
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                pct != null ? '${pct.toStringAsFixed(0)}%' : '--',
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: scoreColor,
                ),
              ),
              const SizedBox(width: 12),
              if (letter != '-')
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scoreColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: scoreColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Attendance: ${attPct != null ? '$attPct%' : '-'}  ($present/$total days)',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemarkCard(ThemeData theme, Map remark) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.2),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.03),
            blurRadius: 6,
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
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.rate_review_outlined,
                  color: AppColors.primary,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Homeroom Remark',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            remark['remark']?.toString() ?? '—',
            style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface),
          ),
          if ((remark['conductGrade']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Conduct: ${remark['conductGrade']}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.success,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subjectCard(Map<String, dynamic> s) {
    final theme = Theme.of(context);
    final summary = (s['summary'] as Map?) ?? const {};
    final entries = ((s['entries'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final avgPct = summary['averagePercent'] as num?;
    final letter = summary['letterGrade']?.toString() ?? '';

    Color scoreColor = theme.colorScheme.onSurface;
    if (avgPct != null) {
      if (avgPct >= 80) {
        scoreColor = AppColors.success;
      } else if (avgPct >= 60)
        scoreColor = AppColors.warning;
      else
        scoreColor = AppColors.error;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ExpansionTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        title: Text(
          s['subjectName']?.toString() ?? '-',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: theme.colorScheme.onSurface,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            children: [
              Text(
                avgPct != null ? '${avgPct.toStringAsFixed(0)}%' : '--',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: scoreColor,
                ),
              ),
              if (letter.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: scoreColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: scoreColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        children: entries.isEmpty
            ? [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No grade entries',
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
              ]
            : entries.map((e) {
                final score = e['score'];
                final maxScore = e['maxScore'] ?? e['maxPoints'] ?? 100;
                final pct = e['percent'] as num?;
                Color c = theme.colorScheme.onSurface;
                if (pct != null) {
                  c = pct >= 80
                      ? AppColors.success
                      : pct >= 60
                      ? AppColors.warning
                      : AppColors.error;
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e['title']?.toString() ?? '-',
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              (e['type']?.toString() ?? '').toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        score != null ? '$score/$maxScore' : '—',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: c,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
      ),
    );
  }
}
