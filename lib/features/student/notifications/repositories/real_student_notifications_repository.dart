import 'dart:convert';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routes/route_names.dart';
import '../../../../core/services/local_cache_service.dart';
import '../../../../core/services/storage_service.dart';
import '../models/notification_model.dart';
import 'student_notifications_repository.dart';

class RealStudentNotificationsRepository
    implements StudentNotificationsRepository {
  final ApiClient _api;
  final StorageService _storage;
  final LocalCacheService _cacheService;

  List<NotificationModel>? _cache;
  DateTime? _fetchedAt;
  Future<List<NotificationModel>>? _inFlight;
  // No TTL - rely on persistent cache + network fetch

  RealStudentNotificationsRepository({
    ApiClient? apiClient,
    required StorageService storageService,
    required LocalCacheService cacheService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService,
       _cacheService = cacheService;

  @override
  Future<List<NotificationModel>> fetchNotifications() async {
    final userId = await _currentUserId();
    _restoreCache(userId);
    if (_cache != null && _fetchedAt != null) {
      final age = DateTime.now().difference(_fetchedAt!);
      // Return in-memory cache if available (no TTL check)
    }

    if (_inFlight != null) return _inFlight!;

    final future = _fetchFresh();
    _inFlight = future;
    try {
      final data = await future;
      _cache = data;
      _fetchedAt = DateTime.now();
      await _persistCache(userId);
      return data;
    } catch (_) {
      if (_cache != null) return _cache!;
      rethrow;
    } finally {
      _inFlight = null;
    }
  }

  Future<List<NotificationModel>> _fetchFresh() async {
    final list = await _api.getList(ApiConstants.notifications);
    final results = <NotificationModel>[];
    
    for (final raw in list.whereType<Map>()) {
      try {
        final map = Map<String, dynamic>.from(raw);
        results.add(_toNotification(map));
      } catch (e) {
        print('Skipping malformed notification: $e');
      }
    }
    return results;
  }

  @override
  Future<void> markAsRead(String id) async {
    await _api.patch(ApiConstants.notificationRead(id));
    _cache = _cache
        ?.map((item) => item.id == id ? item.copyWith(isRead: true) : item)
        .toList();
    _fetchedAt = DateTime.now();
    await _persistCache(await _currentUserId());
  }

  @override
  Future<void> markAsUnread(String id) async {
    await _api.patch(ApiConstants.notificationUnread(id));
    _cache = _cache
        ?.map((item) => item.id == id ? item.copyWith(isRead: false) : item)
        .toList();
    _fetchedAt = DateTime.now();
    await _persistCache(await _currentUserId());
  }

  @override
  Future<void> markAllAsRead() async {
    await _api.post(ApiConstants.notificationsReadAll);
    _cache = _cache?.map((item) => item.copyWith(isRead: true)).toList();
    _fetchedAt = DateTime.now();
    await _persistCache(await _currentUserId());
  }

  NotificationModel _toNotification(Map<String, dynamic> raw) {
    final payload = _decodePayload(raw['payloadJson']);
    final route = _routeName(payload);
    final routeArgs = _routeArgs(payload);

    return NotificationModel(
      id: (raw['id'] ?? '').toString(),
      title: (raw['title'] ?? 'Notification').toString(),
      body: (raw['body'] ?? '').toString(),
      type: (raw['type'] ?? 'system').toString(),
      isRead: raw['readAt'] != null,
      createdAt:
          DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      routeName: route,
      routeArgs: routeArgs,
    );
  }

  Map<String, dynamic>? _decodePayload(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is String && value.isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        return null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  String? _routeName(Map<String, dynamic>? payload) {
    if (payload == null || payload.isEmpty) return null;

    final explicit = (payload['routeName'] ?? payload['route'] ?? '').toString();
    if (explicit.isNotEmpty) return explicit;

    if (_nonEmpty(payload['announcementId'])) {
      return RouteNames.studentAnnouncementDetail;
    }
    if (_nonEmpty(payload['assignmentId'])) {
      return RouteNames.studentAssignmentDetail;
    }
    if (_nonEmpty(payload['examId'])) {
      return RouteNames.studentExamAttempt;
    }
    if (_nonEmpty(payload['conversationId']) ||
        _nonEmpty(payload['chatId']) ||
        _nonEmpty(payload['threadId'])) {
      return RouteNames.studentChatConversation;
    }
    if (_nonEmpty(payload['eventId']) || _nonEmpty(payload['calendarEventId'])) {
      return RouteNames.studentCalendarEventDetail;
    }
    if (_nonEmpty(payload['resourceId'])) {
      return RouteNames.studentCourseResourceDetail;
    }
    if (_nonEmpty(payload['subjectId']) &&
        (payload['type']?.toString().toLowerCase().contains('grade') == true ||
            payload['screen']?.toString().toLowerCase() == 'grades')) {
      return RouteNames.studentSubjectGrades;
    }
    if (_nonEmpty(payload['gradeId']) ||
        payload['type']?.toString().toLowerCase() == 'grade') {
      return RouteNames.studentGrades;
    }
    if (payload['type']?.toString().toLowerCase() == 'attendance') {
      return RouteNames.studentAttendance;
    }
    if (payload['type']?.toString().toLowerCase() == 'gamification' ||
        _nonEmpty(payload['badgeId'])) {
      return RouteNames.studentGamification;
    }
    return null;
  }

  Map<String, String>? _routeArgs(Map<String, dynamic>? payload) {
    if (payload == null || payload.isEmpty) return null;

    final args = <String, String>{};

    void put(String key, dynamic value) {
      final text = value?.toString() ?? '';
      if (text.isNotEmpty) args[key] = text;
    }

    put('announcementId', payload['announcementId']);
    put('assignmentId', payload['assignmentId']);
    put('examId', payload['examId']);
    put(
      'conversationId',
      payload['conversationId'] ?? payload['chatId'] ?? payload['threadId'],
    );
    put('title', payload['title'] ?? payload['conversationTitle']);
    put('eventId', payload['eventId'] ?? payload['calendarEventId']);
    put('resourceId', payload['resourceId']);
    put('subjectId', payload['subjectId']);
    put('subjectName', payload['subjectName']);
    put('selectedTerm', payload['selectedTerm'] ?? payload['term']);

    if (args.isEmpty) return null;
    return args;
  }

  bool _nonEmpty(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isNotEmpty;
  }

  Future<String> _currentUserId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  String _cacheKey(String userId) => userId.isEmpty
      ? 'student_notifications_v1'
      : 'student_notifications_v1_$userId';

  @override
  List<NotificationModel>? getCached() => _cache;

  @override
  void clearCache() {
    _cache = null;
    _fetchedAt = null;
    _inFlight = null;
  }

  void _restoreCache(String userId) {
    if (_cache != null) return;
    final entry = _cacheService.read(_cacheKey(userId));
    if (entry == null || entry.data is! List) return;
    _cache = (entry.data as List)
        .whereType<Map<String, dynamic>>()
        .map(NotificationModel.fromJson)
        .toList();
    _fetchedAt = entry.savedAt;
  }

  Future<void> _persistCache(String userId) async {
    if (_cache == null) return;
    await _cacheService.write(
      _cacheKey(userId),
      _cache!.map((item) => item.toJson()).toList(),
    );
  }
}
