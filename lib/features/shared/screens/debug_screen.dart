import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/sqlite_sync_service.dart';

class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  final TextEditingController _classIdController = TextEditingController();

  bool _loading = true;
  bool _flushing = false;
  bool _simulatedOffline = false;

  bool? _online;
  List<Map<String, dynamic>> _syncQueue = [];
  List<Map<String, dynamic>> _drafts = [];
  List<Map<String, dynamic>> _cachedStudents = [];
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _classIdController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _statusMessage = null;
    });

    try {
      final classId = _classIdController.text.trim();
      // Use cached status for immediate UI update, but also get fresh check
      final onlineFresh = await ConnectivityService.instance.isOnline;
      final results = await Future.wait([
        Future.value(onlineFresh),
        AppDatabase.instance.getPendingMutations(),
        if (classId.isNotEmpty)
          AppDatabase.instance.getUnsynced(classId)
        else
          Future.value(<Map<String, dynamic>>[]),
        if (classId.isNotEmpty)
          AppDatabase.instance.getCachedClassStudents(classId)
        else
          Future.value(<Map<String, dynamic>>[]),
      ]);

      if (!mounted) return;
      setState(() {
        _online = results[0] as bool;
        _syncQueue = (results[1] as List).cast<Map<String, dynamic>>();
        _drafts = (results[2] as List).cast<Map<String, dynamic>>();
        _cachedStudents = (results[3] as List).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Refresh failed: $e';
        _loading = false;
      });
    }
  }

  Future<void> _toggleSimulatedOffline() async {
    if (_simulatedOffline) {
      ConnectivityService.instance.debugSimulateReconnect();
      setState(() => _simulatedOffline = false);
    } else {
      ConnectivityService.instance.debugSimulateOffline();
      setState(() => _simulatedOffline = true);
    }
    await _refresh();
  }

  Future<void> _simulateReconnect() async {
    ConnectivityService.instance.debugSimulateReconnect();
    setState(() {
      _simulatedOffline = false;
    });
    await _refresh();
  }

  Future<void> _flushQueue() async {
    setState(() => _flushing = true);
    try {
      await SqliteSyncService.instance.flush();
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Sync queue flushed.';
      });
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Flush failed: $e';
      });
    } finally {
      if (mounted) setState(() => _flushing = false);
    }
  }

  Future<void> _openDocs() async {
    final uri = Uri.parse(ApiConstants.docsUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  Widget _infoCard({required String label, required String value}) {
    return Card(
      child: ListTile(
        dense: true,
        title: Text(label),
        subtitle: Text(value),
      ),
    );
  }

  Widget _rowCard(Map<String, dynamic> row) {
    return Card(
      child: ListTile(
        dense: true,
        title: Text(row['path']?.toString() ?? row['student_id']?.toString() ?? '-'),
        subtitle: Text(
          [
            if (row['method'] != null) 'Method: ${row['method']}',
            if (row['status'] != null) 'Status: ${row['status']}',
            if (row['retry_count'] != null) 'Retries: ${row['retry_count']}',
            if (row['synced'] != null) 'Synced: ${row['synced']}',
            if (row['queued_at'] != null) 'Queued: ${row['queued_at']}',
            if (row['drafted_at'] != null) 'Drafted: ${row['drafted_at']}',
          ].join(' • '),
        ),
        trailing: row['synced'] == 1
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.schedule, color: Colors.orange),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final classId = _classIdController.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Debug'),
        actions: [
          IconButton(
            tooltip: 'Open API docs',
            onPressed: _openDocs,
            icon: const Icon(Icons.menu_book_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_statusMessage != null) ...[
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_statusMessage!),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _sectionTitle('Connection'),
            _infoCard(
              label: 'Connectivity Status',
              value: _loading
                  ? 'Loading...'
                  : (_online == true ? '🟢 Online' : '🔴 Offline'),
            ),
            _infoCard(
              label: 'Cached Status',
              value: ConnectivityService.instance.isOnlineCached ? '🟢 Online' : '🔴 Offline',
            ),
            _infoCard(
              label: 'Debug Mode',
              value: ConnectivityService.instance.debugForceOffline 
                  ? '🧪 Simulated Offline' 
                  : '🟢 Normal (Real connectivity)',
            ),
            _infoCard(label: 'API base URL', value: ApiConstants.baseUrl),
            _infoCard(label: 'API docs URL', value: ApiConstants.docsUrl),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                ElevatedButton.icon(
                  onPressed: _toggleSimulatedOffline,
                  icon: Icon(
                    _simulatedOffline ? Icons.wifi : Icons.wifi_off,
                  ),
                  label: Text(
                    _simulatedOffline ? 'Disable Offline' : 'Simulate Offline',
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _simulateReconnect,
                  icon: const Icon(Icons.sync),
                  label: const Text('Simulate Reconnect'),
                ),
                ElevatedButton.icon(
                  onPressed: _flushing ? null : _flushQueue,
                  icon: _flushing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Flush Sync Queue'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _sectionTitle('Class inspection'),
            TextField(
              controller: _classIdController,
              decoration: InputDecoration(
                labelText: 'Class ID',
                hintText: 'Paste a class offering id',
                suffixIcon: IconButton(
                  tooltip: 'Refresh class data',
                  icon: const Icon(Icons.search),
                  onPressed: _refresh,
                ),
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _refresh(),
            ),
            const SizedBox(height: 12),
            _infoCard(
              label: 'Pending mutations',
              value: '${_syncQueue.length}',
            ),
            _infoCard(
              label: 'Unsynced drafts for this class',
              value: '${_drafts.length}',
            ),
            _infoCard(
              label: 'Cached roster rows for this class',
              value: '${_cachedStudents.length}',
            ),
            const SizedBox(height: 8),
            if (_syncQueue.isNotEmpty) ...[
              _sectionTitle('Sync queue'),
              ..._syncQueue.map(_rowCard),
            ],
            if (_drafts.isNotEmpty) ...[
              const SizedBox(height: 12),
              _sectionTitle('Attendance drafts'),
              ..._drafts.map(_rowCard),
            ],
            if (_cachedStudents.isNotEmpty) ...[
              const SizedBox(height: 12),
              _sectionTitle('Cached class students'),
              ..._cachedStudents.map(_rowCard),
            ],
            if (classId.isEmpty) ...[
              const SizedBox(height: 12),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Enter a class ID to inspect attendance drafts and cached roster rows.',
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