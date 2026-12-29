import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';

const _statusLabels = {
  'not_started': 'Not started',
  'in_progress': 'In progress',
  'submitted': 'Submitted',
};

class LiveExamMonitoringScreen extends StatefulWidget {
  const LiveExamMonitoringScreen({
    super.key,
    required this.examId,
    required this.examTitle,
  });

  final String examId;
  final String examTitle;

  @override
  State<LiveExamMonitoringScreen> createState() =>
      _LiveExamMonitoringScreenState();
}

class _LiveExamMonitoringScreenState extends State<LiveExamMonitoringScreen> {
  List<Map<String, dynamic>>? _students;
  String? _error;
  String _filter = 'all';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final students = await ApiService().getExamRoster(widget.examId);
      if (!mounted) return;
      setState(() {
        _students = students;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _control(
    String attemptId,
    String action, {
    String? message,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ApiService().controlAttempt(attemptId, action, message: message);
      await _refresh();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _warn(String attemptId) async {
    var message = '';
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Warn student'),
        content: TextField(
          autofocus: true,
          onChanged: (v) => message = v,
          decoration: const InputDecoration(hintText: 'Message'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (send ?? false) {
      await _control(attemptId, 'warn', message: message.trim());
    }
  }

  Future<void> _forceSubmit(String attemptId, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Force submit?'),
        content: Text('This ends the exam for $name immediately.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await _control(attemptId, 'force_submit');
  }

  Widget _actions(Map<String, dynamic> student, String name) {
    final attemptId = student['attemptId'] as String?;
    final locked = student['isLocked'] == true;
    if (attemptId == null || (student['status'] != 'in_progress' && !locked)) {
      return const SizedBox.shrink();
    }
    return PopupMenuButton<String>(
      onSelected: (action) {
        if (action == 'warn') _warn(attemptId);
        if (action == 'force_submit') _forceSubmit(attemptId, name);
        if (action == 'allow_rejoin') _control(attemptId, 'allow_rejoin');
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'warn', child: Text('Warn')),
        const PopupMenuItem(value: 'force_submit', child: Text('Force submit')),
        if (locked)
          const PopupMenuItem(
            value: 'allow_rejoin',
            child: Text('Allow rejoin'),
          ),
      ],
    );
  }

  bool _matches(Map<String, dynamic> student) => switch (_filter) {
    'all' => true,
    'flagged' =>
      (student['violationCount'] as num? ?? 0) > 0 ||
          student['isLocked'] == true,
    final status => student['status'] == status,
  };

  @override
  Widget build(BuildContext context) {
    final students = _students;
    return Scaffold(
      appBar: AppBar(title: Text(widget.examTitle)),
      body: students == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : FilledButton(
                      onPressed: _refresh,
                      child: Text('$_error Retry'),
                    ),
            )
          : Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text('Not updating: $_error'),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final filter in const {
                      'all': 'All',
                      'flagged': 'Flagged',
                      'in_progress': 'In progress',
                      'submitted': 'Submitted',
                    }.entries)
                      ChoiceChip(
                        label: Text(filter.value),
                        selected: _filter == filter.key,
                        onSelected: (_) => setState(() => _filter = filter.key),
                      ),
                  ],
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      children: [
                        for (final student in students.where(_matches))
                          Builder(
                            builder: (context) {
                              final name =
                                  '${student['firstName'] ?? ''} ${student['lastName'] ?? ''}'
                                      .trim();
                              final violations =
                                  student['violationCount'] as num? ?? 0;
                              return ListTile(
                                title: Text(name),
                                subtitle: Text(
                                  [
                                    _statusLabels[student['status']] ?? '',
                                    if (violations > 0)
                                      '$violations violation(s)',
                                    if (student['isLocked'] == true) 'Locked',
                                  ].join(' · '),
                                ),
                                trailing: _actions(student, name),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
