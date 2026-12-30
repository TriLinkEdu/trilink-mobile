import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/services/response_mappers.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../shared/widgets/role_page_background.dart';

class ReportComparisonScreen extends StatefulWidget {
  final String? studentId;

  const ReportComparisonScreen({super.key, this.studentId});

  @override
  State<ReportComparisonScreen> createState() => _ReportComparisonScreenState();
}

class _ReportComparisonScreenState extends State<ReportComparisonScreen> {
  bool _loading = true;
  String? _error;
  PeriodSummary _current = const PeriodSummary();
  PeriodSummary _previous = const PeriodSummary();
  String _studentId = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      setState(() {
        _loading = true;
        _error = null;
      });

      _studentId = widget.studentId ?? '';
      if (_studentId.isEmpty) {
        final children = await ApiService().getMyChildren();
        if (children.isNotEmpty) {
          _studentId = children.first['studentId'] as String? ?? '';
        }
      }

      if (_studentId.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
        });
        return;
      }

      final now = DateTime.now();
      String day(int daysAgo) => now
          .subtract(Duration(days: daysAgo))
          .toIso8601String()
          .substring(0, 10);
      final data = await ApiService().getPeriodComparisonReport(
        _studentId,
        period1Start: day(59),
        period1End: '${day(30)}T23:59:59.999Z',
        period2Start: day(29),
        period2End: '${day(0)}T23:59:59.999Z',
      );
      if (!mounted) return;
      setState(() {
        _previous = PeriodSummary.fromJson(data['period1']);
        _current = PeriodSummary.fromJson(data['period2']);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Compare Reports')),
      body: RolePageBackground(
        flavor: RoleThemeFlavor.parent,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SkeletonListTiles(count: 5, showAvatar: false),
              )
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _loadData,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            : _current.isEmpty && _previous.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.compare_arrows,
                      size: 56,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No comparison data available',
                      style: TextStyle(
                        fontSize: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildMetric(
                        'Attendance',
                        _current.attendanceRate == null
                            ? null
                            : _current.attendanceRate! * 100,
                        _previous.attendanceRate == null
                            ? null
                            : _previous.attendanceRate! * 100,
                        '%',
                      ),
                      const SizedBox(height: 16),
                      _buildMetric(
                        'Average exam score',
                        _current.examAverage,
                        _previous.examAverage,
                        ' pts',
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildMetric(
    String title,
    double? current,
    double? previous,
    String unit,
  ) {
    String text(double? value) =>
        value == null ? '--' : '${value.round()}$unit';
    final change = current == null || previous == null
        ? null
        : current.round() - previous.round();
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ComparisonBlock(
                    label: 'Last 30 days',
                    value: text(current),
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ComparisonBlock(
                    label: 'Previous 30 days',
                    value: text(previous),
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (change != null) ...[
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'Change: ${change > 0 ? '+' : ''}$change$unit',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: change < 0 ? AppColors.error : AppColors.secondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComparisonBlock extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _ComparisonBlock({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
