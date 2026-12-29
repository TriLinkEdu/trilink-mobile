import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../constants/api_constants.dart';
import '../services/storage_service.dart';

/// Connection state for the chat socket, surfaced to the UI so it can show a
/// "reconnecting" hint and fall back to polling when needed.
enum ChatSocketStatus { disconnected, connecting, connected }

/// Single Socket.IO connection to the backend chat gateway, shared across all
/// chat screens. Mirrors the gateway protocol:
///   server → client: message:new, message:update, conversation:update,
///                     typing:update, presence:update, read:update
///   client → server: conversation:join, conversation:leave, typing:update,
///                     read:update
class ChatRealtimeService {
  ChatRealtimeService._internal();
  static final ChatRealtimeService _instance =
      ChatRealtimeService._internal();
  factory ChatRealtimeService() => _instance;

  final StorageService _storage = StorageService();
  io.Socket? _socket;

  // Broadcast streams — multiple screens can listen concurrently.
  final _messageNew = StreamController<Map<String, dynamic>>.broadcast();
  final _conversationUpdate =
      StreamController<Map<String, dynamic>>.broadcast();
  final _typing = StreamController<TypingEvent>.broadcast();
  final _read = StreamController<ReadEvent>.broadcast();
  final _presence = StreamController<PresenceEvent>.broadcast();
  final _status =
      StreamController<ChatSocketStatus>.broadcast();

  ChatSocketStatus _currentStatus = ChatSocketStatus.disconnected;

  /// A `message:new`/`message:update` payload (the enriched message object).
  Stream<Map<String, dynamic>> get onMessage => _messageNew.stream;
  Stream<Map<String, dynamic>> get onConversationUpdate =>
      _conversationUpdate.stream;
  Stream<TypingEvent> get onTyping => _typing.stream;
  Stream<ReadEvent> get onRead => _read.stream;
  Stream<PresenceEvent> get onPresence => _presence.stream;
  Stream<ChatSocketStatus> get onStatus => _status.stream;
  ChatSocketStatus get status => _currentStatus;

  bool get isConnected => _socket?.connected ?? false;

  /// Connect if we have a token and aren't already connected. Safe to call
  /// repeatedly (e.g. each time a chat screen opens).
  void ensureConnected() {
    final token = _storage.accessTokenSync;
    if (token == null || token.isEmpty) return;
    if (_socket != null) {
      if (!(_socket!.connected)) _socket!.connect();
      return;
    }

    _setStatus(ChatSocketStatus.connecting);

    // Gateway lives at the host root (namespace '/'), not under /api.
    final socket = io.io(
      ApiConstants.fileBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .setQuery({'token': token})
          .build(),
    );

    socket.onConnect((_) {
      _setStatus(ChatSocketStatus.connected);
      socket.emit('auth:hello', {'token': token});
    });
    socket.onDisconnect((_) => _setStatus(ChatSocketStatus.disconnected));
    socket.onConnectError((_) => _setStatus(ChatSocketStatus.disconnected));
    socket.onError((_) {});

    socket.on('message:new', (data) => _emitMessage(data));
    socket.on('message:update', (data) => _emitMessage(data));
    socket.on('conversation:update', (data) {
      final map = _asMap(data);
      if (map != null) _conversationUpdate.add(map);
    });
    socket.on('typing:update', (data) {
      final map = _asMap(data);
      if (map == null) return;
      _typing.add(TypingEvent(
        conversationId: (map['conversationId'] ?? '').toString(),
        userId: (map['userId'] ?? '').toString(),
        isTyping: map['isTyping'] == true,
      ));
    });
    socket.on('read:update', (data) {
      final map = _asMap(data);
      if (map == null) return;
      _read.add(ReadEvent(
        conversationId: (map['conversationId'] ?? '').toString(),
        userId: (map['userId'] ?? '').toString(),
        lastReadMessageId: (map['lastReadMessageId'] ?? '').toString(),
      ));
    });
    socket.on('presence:update', (data) {
      final map = _asMap(data);
      if (map == null) return;
      _presence.add(PresenceEvent(
        userId: (map['userId'] ?? '').toString(),
        isOnline: map['isOnline'] == true,
      ));
    });

    _socket = socket;
    socket.connect();
  }

  void joinConversation(String conversationId) {
    _socket?.emit('conversation:join', {'conversationId': conversationId});
  }

  void leaveConversation(String conversationId) {
    _socket?.emit('conversation:leave', {'conversationId': conversationId});
  }

  void sendTyping(String conversationId, bool isTyping) {
    _socket?.emit(
      'typing:update',
      {'conversationId': conversationId, 'isTyping': isTyping},
    );
  }

  void sendRead(String conversationId, String messageId) {
    if (messageId.isEmpty) return;
    _socket?.emit(
      'read:update',
      {'conversationId': conversationId, 'messageId': messageId},
    );
  }

  /// Tear the connection down on logout so the next user starts clean.
  void disconnect() {
    try {
      _socket?.dispose();
    } catch (_) {}
    _socket = null;
    _setStatus(ChatSocketStatus.disconnected);
  }

  void _emitMessage(dynamic data) {
    final map = _asMap(data);
    if (map != null) _messageNew.add(map);
  }

  void _setStatus(ChatSocketStatus s) {
    _currentStatus = s;
    if (!_status.isClosed) _status.add(s);
  }

  Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map) {
      return data.map((k, v) => MapEntry(k.toString(), v));
    }
    if (kDebugMode) debugPrint('[chat-rt] non-map payload: $data');
    return null;
  }
}

class TypingEvent {
  final String conversationId;
  final String userId;
  final bool isTyping;
  const TypingEvent({
    required this.conversationId,
    required this.userId,
    required this.isTyping,
  });
}

class ReadEvent {
  final String conversationId;
  final String userId;
  final String lastReadMessageId;
  const ReadEvent({
    required this.conversationId,
    required this.userId,
    required this.lastReadMessageId,
  });
}

class PresenceEvent {
  final String userId;
  final bool isOnline;
  const PresenceEvent({required this.userId, required this.isOnline});
}
