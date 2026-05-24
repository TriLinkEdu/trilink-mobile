import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../widgets/offline_banner.dart';
import 'sync_queue_service.dart';

// ignore_for_file: invalid_use_of_visible_for_testing_member

/// Monitors real network connectivity and:
/// - Keeps [OfflineBanner.isOnline] in sync.
/// - Flushes the [SyncQueueService] when connectivity is restored.
class ConnectivityService {
  final SyncQueueService _syncQueue;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _wasOffline = false;

  ConnectivityService({required SyncQueueService syncQueue})
      : _syncQueue = syncQueue;

  Future<void> init() async {
    final results = await Connectivity().checkConnectivity();
    handleResultsForTesting(results);

    _subscription =
        Connectivity().onConnectivityChanged.listen(handleResultsForTesting);
  }

  @visibleForTesting
  void handleResultsForTesting(List<ConnectivityResult> results) {
    final isOnline = results.any((r) => r != ConnectivityResult.none);

    OfflineBanner.isOnline.value = isOnline;

    if (isOnline && _wasOffline) {
      if (kDebugMode) {
        debugPrint('[ConnectivityService] Back online — flushing sync queue');
      }
      _syncQueue.flush();
    }

    if (kDebugMode) {
      debugPrint(
        '[ConnectivityService] ${isOnline ? "Online" : "Offline"} '
        '(${results.map((r) => r.name).join(", ")})',
      );
    }

    _wasOffline = !isOnline;
  }

  void dispose() {
    _subscription?.cancel();
  }
}
