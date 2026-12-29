import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

// ignore_for_file: invalid_use_of_visible_for_testing_member

/// Thin wrapper around connectivity_plus.
/// Call [isOnline] anywhere; listen to [onConnected] to trigger sync.
class ConnectivityService {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  final _connectivity = Connectivity();
  final _onConnectedController = StreamController<void>.broadcast();
  
  // Debug/test overrides
  bool _debugForceOffline = false;
  bool? _isOnlineCached;

  Stream<void> get onConnected => _onConnectedController.stream;

  StreamSubscription<List<ConnectivityResult>>? _sub;

  void init() {
    _sub = _connectivity.onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && !_debugForceOffline) {
        _onConnectedController.add(null);
      }
    });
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
    _isOnlineCached = false;
  }
  
  void debugSimulateReconnect() {
    _debugForceOffline = false;
    _isOnlineCached = true;
    _onConnectedController.add(null);
  }
}
