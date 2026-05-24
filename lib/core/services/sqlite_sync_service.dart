import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../database/app_database.dart';
import '../network/api_client.dart';

/// Replays all pending SQLite sync_queue rows against the live backend.
/// Call [flush] whenever connectivity is restored.
class SqliteSyncService {
  SqliteSyncService._();
  static final SqliteSyncService instance = SqliteSyncService._();

  bool _isFlushing = false;

  Future<void> flush() async {
    if (_isFlushing) return;
    _isFlushing = true;

    try {
      final pending = await AppDatabase.instance.getPendingMutations();
      if (pending.isEmpty) return;

      if (kDebugMode) {
        debugPrint('SqliteSyncService: flushing ${pending.length} items');
      }

      final dio = ApiClient().dio;

      for (final row in pending) {
        final id = row['id'] as String;
        final path = row['path'] as String;
        final method = row['method'] as String;
        final bodyJson = row['body_json'] as String?;
        Map<String, dynamic>? body;
        if (bodyJson != null) {
          try {
            body = Map<String, dynamic>.from(jsonDecode(bodyJson) as Map);
          } catch (_) {}
        }

        try {
          await dio.request(
            path,
            data: body,
            options: Options(method: method),
          );
          await AppDatabase.instance.deleteMutation(id);
          if (kDebugMode) debugPrint('SqliteSyncService: synced $path');
        } catch (e) {
          await AppDatabase.instance.incrementRetry(id);
          if (kDebugMode) {
            debugPrint('SqliteSyncService: failed $path — ${e.toString()}');
          }
        }
      }
    } finally {
      _isFlushing = false;
    }
  }
}
