import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../widgets/offline_banner.dart';
import 'sync_queue_service.dart';

/// Thin wrapper around connectivity_plus.
/// Call [isOnline] anywhere; listen to [onConnected] to trigger sync.
class ConnectivityService {
  ConnectivityService({this.syncQueue});
  static final ConnectivityService instance = ConnectivityService();

  SyncQueueService? syncQueue;

  final _connectivity = Connectivity();
  final _onConnectedController = StreamController<void>.broadcast();

  // Debug/test overrides
  bool _debugForceOffline = false;
  bool? _isOnlineCached;

  Stream<void> get onConnected => _onConnectedController.stream;

  StreamSubscription<List<ConnectivityResult>>? _sub;

  void init() {
    _sub = _connectivity.onConnectivityChanged.listen(_handleResults);
    _connectivity.checkConnectivity().then(_handleResults, onError: (_) {});
  }

  @visibleForTesting
  void handleResultsForTesting(List<ConnectivityResult> results) =>
      _handleResults(results);

  void _handleResults(List<ConnectivityResult> results) {
    if (_debugForceOffline) return;
    _setOnline(results.any((r) => r != ConnectivityResult.none));
  }

  void _setOnline(bool online) {
    final wasOnline = _isOnlineCached ?? true;
    _isOnlineCached = online;
    OfflineBanner.isOnline.value = online;
    if (online && !wasOnline) {
      _onConnectedController.add(null);
      syncQueue?.flush();
    }
  }

  void dispose() {
    _sub?.cancel();
    _onConnectedController.close();
  }

  Future<bool> get isOnline async {
    if (_debugForceOffline) return false;
    final results = await _connectivity.checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  bool get isOnlineCached => _isOnlineCached ?? true;

  bool get debugForceOffline => _debugForceOffline;

  void debugSimulateOffline() {
    _debugForceOffline = true;
    _setOnline(false);
  }

  void debugSimulateReconnect() {
    _debugForceOffline = false;
    _setOnline(true);
  }
}
