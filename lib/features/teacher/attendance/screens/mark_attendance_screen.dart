import 'package:flutter/material.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/connectivity_service.dart';
import 'package:intl/intl.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/theme/app_colors.dart';

/// Mark attendance for a specific class session.
/// Works fully offline — marks are saved to SQLite and synced when online.
class MarkAttendanceScreen extends StatefulWidget {
  final String classId;
  final String subjectName;
  final String sessionId;

  const MarkAttendanceScreen({
    super.key,
    required this.classId,
    required this.subjectName,
    this.sessionId = '',
  });

  @override
  State<MarkAttendanceScreen> createState() => _MarkAttendanceScreenState();
}

class _MarkAttendanceScreenState extends State<MarkAttendanceScreen> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  bool _isOffline = false;

  List<Map<String, dynamic>> _students = [];
  final Map<String, String> _statusMap = {};

  static const _statusOptions = ['present', 'absent', 'late', 'excused'];

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // Always read from SQLite first
    final cached = await AppDatabase.instance.getCachedClassStudents(
      widget.classId,
    );
    final draftMap = await AppDatabase.instance.getDraftStatusMap(
      widget.classId,
    );

    if (cached.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _students = cached;
        // Pre-fill with any saved drafts, defaulting to present
        for (final s in cached) {
          final id = s['id'] as String;
          _statusMap[id] = draftMap[id] ?? 'present';
        }
        _loading = false;
      });

      // Revalidate in background if online
      final online = await ConnectivityService.instance.isOnline;
      if (!online) {
        if (mounted) setState(() => _isOffline = true);
        return;
      }
      _refreshFromNetwork(silent: true);
      return;
    }

    // No cache — must go to network
    final online = await ConnectivityService.instance.isOnline;
    if (!online) {
      if (!mounted) return;
      setState(() {
        _isOffline = true;
        _error = 'No internet and no cached roster. Connect to load students.';
        _loading = false;
      });
      return;
    }

    await _refreshFromNetwork(silent: false);
  }

  Future<void> _refreshFromNetwork({required bool silent}) async {
    try {
      final response = await ApiService().getClassStudents(widget.classId);
      if (!mounted) return;
      final raw = (response['students'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final mapped = raw
          .map(
            (s) => {
              'id': s['studentId'] ?? '',
              'firstName': s['firstName'] ?? '',
              'lastName': s['lastName'] ?? '',
              'email': s['email'] ?? '',
              'enrollmentId': s['enrollmentId'] ?? '',
            },
          )
          .toList();
      await AppDatabase.instance.upsertClassStudents(widget.classId, mapped);
      if (!mounted) return;
      setState(() {
        _students = mapped;
        for (final s in mapped) {
          final id = s['id'] as String;
          _statusMap.putIfAbsent(id, () => 'present');
        }
        _loading = false;
        _isOffline = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = userMessage(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_students.isEmpty) return;
    setState(() => _submitting = true);

    final online = await ConnectivityService.instance.isOnline;

    if (!online) {
      // Save all marks as drafts and enqueue a single sync task.
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final marks = <Map<String, dynamic>>[];
      final localIds = <String>[];

      for (final s in _students) {
        final sid = s['id'] as String;
        final status = _statusMap[sid] ?? 'present';
        final localId = '${widget.classId}_${widget.sessionId}_$sid';
        await AppDatabase.instance.upsertAttendanceDraft(
          localId: localId,
          classId: widget.classId,
          sessionId: widget.sessionId,
          studentId: sid,
          status: status,
        );
        marks.add({'studentId': sid, 'status': status});
        localIds.add(localId);
      }

      await AppDatabase.instance.enqueueMutation(
        path: '/_offline/attendance-session',
        method: 'POST',
        body: {
          'classId': widget.classId,
          'date': today,
          'marks': marks,
          'localIds': localIds,
        },
        feature: 'attendance',
      );

      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saved offline — will sync when connected'),
          backgroundColor: Colors.orange,
        ),
      );
      Navigator.pop(context, {'queued': true});
      return;
    }

    // Online — submit directly
    try {
      final marks = _students.map((s) {
        final sid = s['id'] as String;
        return {'studentId': sid, 'status': _statusMap[sid] ?? 'present'};
      }).toList();

      await ApiService().saveAttendanceMarks(widget.sessionId, marks);

      // Mark any existing drafts as synced
      for (final s in _students) {
        final sid = s['id'] as String;
        await AppDatabase.instance.markDraftSynced(
          '${widget.classId}_${widget.sessionId}_$sid',
        );
      }

      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Attendance submitted successfully'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, {'submitted': true});
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      // Network error during online attempt — save to queue
      for (final s in _students) {
        final sid = s['id'] as String;
        await AppDatabase.instance.upsertAttendanceDraft(
          localId: '${widget.classId}_${widget.sessionId}_$sid',
          classId: widget.classId,
          sessionId: widget.sessionId,
          studentId: sid,
          status: _statusMap[sid] ?? 'present',
        );
        await AppDatabase.instance.enqueueMutation(
          path: '/attendance/mark',
          method: 'POST',
          body: {
            'classId': widget.classId,
            'sessionId': widget.sessionId,
            'studentId': sid,
            'status': _statusMap[sid] ?? 'present',
          },
          feature: 'attendance',
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved offline: ${userMessage(e)}'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  Color _chipColor(String status) {
    switch (status) {
      case 'present':
        return Colors.green;
      case 'late':
        return AppColors.warning;
      case 'excused':
        return AppColors.primary;
      default:
        return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Attendance: ${widget.subjectName}'),
        actions: [
          if (_isOffline)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Icon(Icons.wifi_off, color: Colors.orange, size: 20),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _students.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.wifi_off,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _loadStudents,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                if (_isOffline)
                  Container(
                    width: double.infinity,
                    color: Colors.orange.shade100,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.wifi_off, size: 16, color: Colors.orange),
                        SizedBox(width: 8),
                        Text(
                          'Offline — marks will sync when connected',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _students.length,
                    itemBuilder: (ctx, i) {
                      final s = _students[i];
                      final sid = s['id'] as String;
                      final name = '${s['firstName']} ${s['lastName']}'.trim();
                      final status = _statusMap[sid] ?? 'present';
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : '?',
                            style: TextStyle(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(s['email'] as String? ?? ''),
                        trailing: DropdownButton<String>(
                          value: status,
                          underline: const SizedBox(),
                          borderRadius: BorderRadius.circular(10),
                          items: _statusOptions
                              .map(
                                (opt) => DropdownMenuItem(
                                  value: opt,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _chipColor(
                                        opt,
                                      ).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      opt[0].toUpperCase() + opt.substring(1),
                                      style: TextStyle(
                                        color: _chipColor(opt),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null)
                              setState(() => _statusMap[sid] = val);
                          },
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              _isOffline
                                  ? Icons.save_outlined
                                  : Icons.check_circle_outline,
                            ),
                      label: Text(
                        _isOffline ? 'Save Offline' : 'Submit Attendance',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
