import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Production-grade connectivity service with state caching and verification.
///
/// Features:
/// - Caches online/offline state to reduce repeated checks
/// - Detects connectivity changes (WiFi/cellular/none)
/// - Fires [onConnected] event when transition to online occurs
/// - Performs periodic verification of actual internet access
/// - Includes debug mode for testing without airplane mode
class ConnectivityService {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  final _connectivity = Connectivity();
  final _onConnectedController = StreamController<void>.broadcast();
  final _onDisconnectedController = StreamController<void>.broadcast();

  Stream<void> get onConnected => _onConnectedController.stream;
  Stream<void> get onDisconnected => _onDisconnectedController.stream;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _verificationTimer;

  bool _cachedOnline = true; // Assume online initially
  bool _initialized = false;

  /// Set to true during development/testing to simulate offline mode.
  // ignore: prefer_final_fields
  bool debugForceOffline = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // Check initial connectivity state
    await _updateConnectivityState();

    // Listen to connectivity changes
    _connectivitySub = _connectivity.onConnectivityChanged.listen((results) {
      _handleConnectivityChange(results);
    });

    // Start periodic verification (every 30 seconds) to catch internet loss
    _startPeriodicVerification();

    print('[Connectivity] Initialized - initial state: $_cachedOnline');
  }

  void dispose() {
    _connectivitySub?.cancel();
    _verificationTimer?.cancel();
    _onConnectedController.close();
    _onDisconnectedController.close();
    print('[Connectivity] Disposed');
  }

  /// Get current cached connectivity state (lightweight, no await needed for UI)
  bool get isOnlineCached => debugForceOffline ? false : _cachedOnline;

  /// Get current connectivity state (performs fresh check)
  Future<bool> get isOnline async {
    if (debugForceOffline) return false;
    final results = await _connectivity.checkConnectivity();
    final hasConnectivity = results.any((r) => r != ConnectivityResult.none);
    return hasConnectivity;
  }

  /// Handle connectivity state changes
  Future<void> _handleConnectivityChange(
    List<ConnectivityResult> results,
  ) async {
    final wasOnline = _cachedOnline;
    final hasConnectivity = results.any((r) => r != ConnectivityResult.none);

    print(
      '[Connectivity] Change detected: ${results.join(', ')} '
      '(hasConnectivity: $hasConnectivity, wasOnline: $wasOnline)',
    );

    _cachedOnline = hasConnectivity;

    // Fire events on state change
    if (!wasOnline && hasConnectivity) {
      print('[Connectivity] Transitioned to ONLINE → triggering sync');
      _onConnectedController.add(null);
    } else if (wasOnline && !hasConnectivity) {
      print('[Connectivity] Transitioned to OFFLINE');
      _onDisconnectedController.add(null);
    }
  }

  /// Update cached state from current connectivity
  Future<void> _updateConnectivityState() async {
    try {
      final results = await _connectivity.checkConnectivity();
      final hasConnectivity = results.any((r) => r != ConnectivityResult.none);

      if (_cachedOnline != hasConnectivity) {
        print('[Connectivity] State update: $_cachedOnline → $hasConnectivity');
        await _handleConnectivityChange(results);
      }
    } catch (e) {
      print('[Connectivity] Error checking state: $e');
    }
  }

  /// Periodic verification: re-check connectivity every 30 seconds.
  /// This catches cases where connectivity changes aren't detected immediately.
  void _startPeriodicVerification() {
    _verificationTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      await _updateConnectivityState();
    });
  }

  /// Simulate coming back online (triggers sync flush).
  /// Used in debug screen during testing.
  void debugSimulateReconnect() {
    if (debugForceOffline) {
      debugForceOffline = false;
      print('[Connectivity] Debug: Simulated reconnect');
      _onConnectedController.add(null);
    }
  }

  /// Force offline mode for testing.
  void debugSimulateOffline() {
    debugForceOffline = true;
    print('[Connectivity] Debug: Simulated offline');
    _onDisconnectedController.add(null);
  }
}
