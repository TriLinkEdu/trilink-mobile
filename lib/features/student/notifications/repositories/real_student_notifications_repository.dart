import 'dart:convert';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routes/route_names.dart';
import '../models/notification_model.dart';
import 'student_notifications_repository.dart';

class RealStudentNotificationsRepository
    implements StudentNotificationsRepository {
  final ApiClient _api;

  static List<NotificationModel>? _cache;
  static DateTime? _fetchedAt;
  static Future<List<NotificationModel>>? _inFlight;
  static const Duration _ttl = Duration(seconds: 20);

  RealStudentNotificationsRepository({ApiClient? apiClient})
    : _api = apiClient ?? ApiClient();

  @override
  Future<List<NotificationModel>> fetchNotifications() async {
    if (_cache != null && _fetchedAt != null) {
      final age = DateTime.now().difference(_fetchedAt!);
      if (age < _ttl) return _cache!;
    }

    if (_inFlight != null) return _inFlight!;

    final future = _fetchFresh();
    _inFlight = future;
    final data = await future;
    _inFlight = null;
    _cache = data;
    _fetchedAt = DateTime.now();
    return data;
  }

  Future<List<NotificationModel>> _fetchFresh() async {
    final list = await _api.getList(ApiConstants.notifications);

    return list.whereType<Map<String, dynamic>>().map(_toNotification).toList();
  }

  @override
  Future<void> markAsRead(String id) async {
    await _api.patch(ApiConstants.notificationRead(id));
    _cache = _cache
        ?.map((item) => item.id == id ? item.copyWith(isRead: true) : item)
        .toList();
    _fetchedAt = DateTime.now();
  }

  @override
  Future<void> markAsUnread(String id) async {
    await _api.patch(ApiConstants.notificationUnread(id));
    _cache = _cache
        ?.map((item) => item.id == id ? item.copyWith(isRead: false) : item)
        .toList();
    _fetchedAt = DateTime.now();
  }

  @override
  Future<void> markAllAsRead() async {
    await _api.post(ApiConstants.notificationsReadAll);
    _cache = _cache?.map((item) => item.copyWith(isRead: true)).toList();
    _fetchedAt = DateTime.now();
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
}
