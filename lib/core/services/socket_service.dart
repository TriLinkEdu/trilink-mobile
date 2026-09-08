import 'dart:async';
import 'dart:math';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../constants/api_constants.dart';
import 'storage_service.dart';
import 'package:flutter/foundation.dart';

/// Singleton WebSocket service using Socket.IO.
/// Manages the connection lifecycle, room membership, and exposes
/// typed broadcast streams for each server-emitted event.
class SocketService {
  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;
  SocketService._internal();

  IO.Socket? _socket;
  bool _connected = false;
  int _retryCount = 0;
  static const int _maxRetries = 8;
  String? _token;
  Timer? _reconnectTimer;
  bool _disposed = false;

  // ── Broadcast StreamControllers ──────────────────────────────────────────

  final _messageNewCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _messageUpdateCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _conversationUpdateCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final _presenceUpdateCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final _typingUpdateCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _readUpdateCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _connectionErrorCtrl = StreamController<String>.broadcast();
  final _notificationNewCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  // ── Public streams ────────────────────────────────────────────────────────

  Stream<Map<String, dynamic>> get messageNewStream => _messageNewCtrl.stream;
  Stream<Map<String, dynamic>> get messageUpdateStream =>
      _messageUpdateCtrl.stream;
  Stream<Map<String, dynamic>> get conversationUpdateStream =>
      _conversationUpdateCtrl.stream;
  Stream<Map<String, dynamic>> get presenceUpdateStream =>
      _presenceUpdateCtrl.stream;
  Stream<Map<String, dynamic>> get typingUpdateStream =>
      _typingUpdateCtrl.stream;
  Stream<Map<String, dynamic>> get readUpdateStream => _readUpdateCtrl.stream;
  Stream<String> get connectionErrorStream => _connectionErrorCtrl.stream;
  Stream<Map<String, dynamic>> get notificationNewStream =>
      _notificationNewCtrl.stream;

  bool get isConnected => _connected;

  // Rooms that should stay joined across reconnects.
  final Set<String> _joinedConversationIds = {};
  Timer? _pingTimer;

  // ── Connection ────────────────────────────────────────────────────────────

  /// Derive the Socket.IO base URL by stripping the /api suffix.
  String get _wsUrl {
    final base = ApiConstants.baseUrl;
    // Strip /api suffix — Socket.IO connects at the root.
    // Keep https:// scheme: socket_io_client recognises it as secure and
    // builds correct WSS URLs internally. Converting to wss:// breaks the
    // polling HTTP requests which need https://.
    if (base.endsWith('/api')) {
      return base.substring(0, base.length - 4);
    }
    return base;
  }

  Future<void> connect([String? token]) async {
    final resolvedToken = token ?? _token ?? await _loadCurrentToken();
    if (resolvedToken == null || resolvedToken.isEmpty) return;

    _token = resolvedToken;
    _reconnectTimer?.cancel();

    if (_socket != null) {
      _socket!.dispose();
      _socket = null;
    }

    _disposed = false;

    _socket = IO.io(
      _wsUrl,
      IO.OptionBuilder()
          // websocket-only avoids the polling→upgrade handshake that stalls
          // on Cloud Run's HTTP/2 front-end (results in ~5s close).
          .setTransports(['websocket'])
          .setAuth({'token': resolvedToken})
          .setPath('/socket.io')
          .setTimeout(20000)
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(8)
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(30000)
          .build(),
    );

    _socket!.onConnect((_) {
      _connected = true;
      _retryCount = 0;
      _reconnectTimer?.cancel();
      if (kDebugMode) debugPrint('[SocketService] connected to $_wsUrl');
      _socket!.emit('auth:hello', {'token': resolvedToken});
      // Rejoin every room that screens have requested.
      for (final conversationId in _joinedConversationIds) {
        _socket!.emit('conversation:join', {'conversationId': conversationId});
      }
      _startPing();
    });

    _socket!.onConnectError((err) {
      _connected = false;
      if (kDebugMode) debugPrint('[SocketService] connect_error: $err');
      if (!_disposed) _scheduleReconnect();
    });

    _socket!.onDisconnect((reason) {
      _connected = false;
      _pingTimer?.cancel();
      if (kDebugMode) debugPrint('[SocketService] disconnected: $reason');
      if (!_disposed) _scheduleReconnect();
    });

    _socket!.on('error', (err) {
      _connected = false;
      if (kDebugMode) debugPrint('[SocketService] error: $err');
      if (!_disposed) _scheduleReconnect();
    });

    // ── Server → Client events ──────────────────────────────────────────────

    _socket!.on('message:new', (data) {
      _emit(_messageNewCtrl, data);
    });

    _socket!.on('message:update', (data) {
      _emit(_messageUpdateCtrl, data);
    });

    _socket!.on('conversation:update', (data) {
      _emit(_conversationUpdateCtrl, data);
    });

    _socket!.on('presence:update', (data) {
      _emit(_presenceUpdateCtrl, data);
    });

    _socket!.on('typing:update', (data) {
      _emit(_typingUpdateCtrl, data);
    });

    _socket!.on('read:update', (data) {
      _emit(_readUpdateCtrl, data);
    });

    _socket!.on('notification:new', (data) {
      _emit(_notificationNewCtrl, data);
    });

    _socket!.on('pong', (data) {
      if (kDebugMode) {
        debugPrint('[SocketService] pong received');
      }
    });

    _socket!.connect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    if (_retryCount >= _maxRetries) {
      if (!_connectionErrorCtrl.isClosed) {
        _connectionErrorCtrl.add(
          'Real-time connection failed after $_maxRetries attempts.',
        );
      }
      return;
    }
    final delay = Duration(milliseconds: (pow(2, _retryCount) * 1000).toInt());
    _retryCount++;
    _reconnectTimer = Timer(delay, () {
      connect();
    });
  }

  void _emit(StreamController<Map<String, dynamic>> ctrl, dynamic data) {
    if (_disposed || ctrl.isClosed) return;
    if (data is Map<String, dynamic>) {
      ctrl.add(data);
    } else if (data is Map) {
      ctrl.add(Map<String, dynamic>.from(data));
    }
  }

  // ── Ping / keep-alive ─────────────────────────────────────────────────────

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_connected) {
        _socket?.emit('ping', {'ts': DateTime.now().millisecondsSinceEpoch});
      }
    });
  }

  // ── Room management ───────────────────────────────────────────────────────

  void joinConversation(String conversationId) {
    if (conversationId.isEmpty) return;
    _joinedConversationIds.add(conversationId);
    _socket?.emit('conversation:join', {'conversationId': conversationId});
  }

  void leaveConversation(String conversationId) {
    if (conversationId.isEmpty) return;
    _joinedConversationIds.remove(conversationId);
    _socket?.emit('conversation:leave', {'conversationId': conversationId});
  }

  // ── Presence ──────────────────────────────────────────────────────────────

  void setPresence(String status) {
    _socket?.emit('presence:set', {'status': status});
  }

  // ── Typing ────────────────────────────────────────────────────────────────

  void sendTyping(String conversationId, bool isTyping) {
    _socket?.emit('typing:update', {
      'conversationId': conversationId,
      'isTyping': isTyping,
    });
  }

  /// Start typing indicator
  void startTyping(String conversationId) {
    sendTyping(conversationId, true);
  }

  /// Stop typing indicator
  void stopTyping(String conversationId) {
    sendTyping(conversationId, false);
  }

  // ── Read receipts ─────────────────────────────────────────────────────────

  void sendReadUpdate(String conversationId, String messageId) {
    _socket?.emit('read:update', {
      'conversationId': conversationId,
      'messageId': messageId,
    });
  }

  /// Mark message as read (alias for sendReadUpdate)
  void markAsRead(String conversationId, String messageId) {
    sendReadUpdate(conversationId, messageId);
  }

  Future<String?> _loadCurrentToken() async {
    try {
      return await StorageService().accessToken;
    } catch (_) {
      return _token;
    }
  }

  // ── Disconnect ────────────────────────────────────────────────────────────

  void disconnect() {
    _disposed = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _socket?.dispose();
    _socket = null;
    _connected = false;
    _retryCount = 0;
    _token = null;
    _joinedConversationIds.clear();
  }
}
