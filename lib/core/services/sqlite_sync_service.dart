import 'dart:convert';
import 'package:dio/dio.dart';
import '../constants/api_constants.dart';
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
          if (path == '/_offline/attendance-session') {
            // Special flow: create attendance session then save marks, then mark drafts synced
            final classId = body?['classId'] as String? ?? '';
            final date = body?['date'] as String? ?? '';
            final marks = (body?['marks'] as List<dynamic>?)
                ?.map((m) => Map<String, dynamic>.from(m as Map))
                .toList();
            final localIds = (body?['localIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList();

            if (classId.isEmpty || date.isEmpty || marks == null) {
              throw Exception('Invalid offline attendance payload');
            }

            // 1) Create attendance session on server
            final createResp = await dio.post(
              ApiConstants.attendanceSessions,
              data: {'classOfferingId': classId, 'date': date},
            );
            final created = createResp.data as Map<String, dynamic>?;
            final sessionId = created?['id'] as String?;
            if (sessionId == null || sessionId.isEmpty) {
              throw Exception('Failed to create attendance session');
            }

            // 2) Save marks
            await dio.put(
              ApiConstants.attendanceMarks(sessionId),
              data: {'marks': marks},
            );

            // 3) Mark drafts as synced
            if (localIds != null) {
              for (final lid in localIds) {
                await AppDatabase.instance.markDraftSynced(lid);
              }
            }

            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced attendance session');
            }
          } else if (path == '/feedback/submit') {
            await dio.post(ApiConstants.feedback, data: body);
            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced legacy feedback payload');
            }
          } else if (path == '/calendar/create') {
            final title = body?['title']?.toString() ?? '';
            final date = body?['date']?.toString() ?? '';
            final time = body?['time']?.toString() ?? '';
            final type = body?['type']?.toString() ?? 'other';
            final description = body?['description']?.toString() ?? '';

            final yearResp = await dio.get(ApiConstants.activeAcademicYear);
            final yearData = yearResp.data as Map<String, dynamic>?;
            final yearId = yearData?['id']?.toString();
            if (yearId == null || yearId.isEmpty) {
              throw Exception('No active academic year found');
            }

            await dio.post(
              ApiConstants.calendarEvents,
              data: {
                'academicYearId': yearId,
                'title': title,
                'date': date,
                'time': time,
                'type': type,
                'description': description,
              },
            );
            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced legacy calendar create');
            }
          } else if (path.startsWith('/calendar/')) {
            final eventId = path
                .split('/')
                .where((p) => p.isNotEmpty)
                .toList()
                .last;

            if (eventId.isEmpty) {
              throw Exception('Missing calendar event id');
            }

            if (method.toUpperCase() == 'DELETE') {
              await dio.delete(ApiConstants.calendarEvent(eventId));
            } else {
              await dio.patch(ApiConstants.calendarEvent(eventId), data: body);
            }
            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced legacy calendar mutation');
            }
          } else if (path == '/_offline/calendar-event') {
            final action = body?['action']?.toString() ?? '';
            final eventId = body?['eventId']?.toString() ?? '';
            final title = body?['title']?.toString() ?? '';
            final date = body?['date']?.toString() ?? '';
            final time = body?['time']?.toString() ?? '';
            final type = body?['type']?.toString() ?? 'other';
            final description = body?['description']?.toString() ?? '';

            if (action.isEmpty) {
              throw Exception('Invalid offline calendar payload');
            }

            if (action == 'create') {
              final yearResp = await dio.get(ApiConstants.activeAcademicYear);
              final yearData = yearResp.data as Map<String, dynamic>?;
              final yearId = yearData?['id']?.toString();
              if (yearId == null || yearId.isEmpty) {
                throw Exception('No active academic year found');
              }

              await dio.post(
                ApiConstants.calendarEvents,
                data: {
                  'academicYearId': yearId,
                  'title': title,
                  'date': date,
                  'time': time,
                  'type': type,
                  'description': description,
                },
              );
            } else if (action == 'update') {
              if (eventId.isEmpty) {
                throw Exception('Missing calendar event id');
              }

              await dio.patch(
                ApiConstants.calendarEvent(eventId),
                data: {
                  'title': title,
                  'date': date,
                  'time': time,
                  'type': type,
                  'description': description,
                },
              );
            } else if (action == 'delete') {
              if (eventId.isEmpty) {
                throw Exception('Missing calendar event id');
              }

              await dio.delete(ApiConstants.calendarEvent(eventId));
            } else {
              throw Exception('Unsupported calendar action: $action');
            }

            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced calendar event ($action)');
            }
          } else if (path == '/_offline/chat-media-message') {
            final conversationId = body?['conversationId']?.toString() ?? '';
            final filePath = body?['filePath']?.toString() ?? '';
            final replyToId = body?['replyToId']?.toString();

            if (conversationId.isEmpty || filePath.isEmpty) {
              throw Exception('Invalid offline chat media payload');
            }

            final uploadResponse = await dio.post(
              ApiConstants.chatUpload,
              data: FormData.fromMap({
                'file': await MultipartFile.fromFile(filePath),
              }),
              options: Options(
                headers: {'Content-Type': 'multipart/form-data'},
              ),
            );
            final uploadData = uploadResponse.data as Map<String, dynamic>?;
            final mediaFileId =
                uploadData?['fileId']?.toString() ??
                uploadData?['id']?.toString() ??
                '';
            if (mediaFileId.isEmpty) {
              throw Exception('Failed to upload queued chat media');
            }

            final payload = <String, dynamic>{'mediaFileId': mediaFileId};
            if (replyToId != null && replyToId.isNotEmpty) {
              payload['replyToId'] = replyToId;
            }

            await dio.post(
              ApiConstants.conversationMessages(conversationId),
              data: payload,
            );

            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) {
              debugPrint('SqliteSyncService: synced chat media message');
            }
          } else {
            await dio.request(
              path,
              data: body,
              options: Options(method: method),
            );
            await AppDatabase.instance.deleteMutation(id);
            if (kDebugMode) debugPrint('SqliteSyncService: synced $path');
          }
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
