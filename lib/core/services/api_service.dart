import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../constants/api_constants.dart';
import '../network/api_client.dart';
import '../network/api_exceptions.dart';
import 'api_adapters.dart' as adapt;
import 'storage_service.dart';

typedef Json = Map<String, dynamic>;

/// Data access for the parent and teacher screens. Failures propagate to the
/// caller so that screens show an error instead of stale or made-up data.
class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  final ApiClient _api = ApiClient();

  Future<String> _currentUserId() async =>
      (await StorageService().getUser())?['id']?.toString() ?? '';

  Future<List<Json>> _list(String path, [Map<String, dynamic>? query]) async =>
      adapt.asJsonList(await _api.getList(path, queryParameters: query));

  String _day(DateTime date) => date.toIso8601String().substring(0, 10);

  // ─── Dashboard ──────────────────────────────────────────
  Future<Json> getTeacherDashboard() => _api.get(ApiConstants.dashboardTeacher);

  Future<Json> getChildSummary(String studentId) async =>
      adapt.childSummary(await _api.get(ApiConstants.childSummary(studentId)));

  // ─── Parent ─────────────────────────────────────────────
  Future<List<Json>> getMyChildren() => _list(ApiConstants.myChildren);

  Future<List<Json>> getChildEnrollments(String studentId) =>
      _list(ApiConstants.childEnrollments(studentId));

  Future<Json> _studentReport(String studentId, DateTime from, DateTime to) =>
      _api.get(
        ApiConstants.studentReport(studentId),
        queryParameters: {
          'periodType': 'custom',
          'startDate': _day(from),
          'endDate': _day(to),
        },
      );

  Future<Json> getChildPerformanceReport(String studentId) async {
    final now = DateTime.now();
    return adapt.childPerformance(
      await _studentReport(
        studentId,
        now.subtract(const Duration(days: 180)),
        now,
      ),
    );
  }

  Future<Json> getStudentCompare(String studentId) async {
    final now = DateTime.now();
    final middle = now.subtract(const Duration(days: 90));
    final reports = await Future.wait([
      _studentReport(
        studentId,
        now.subtract(const Duration(days: 180)),
        middle.subtract(const Duration(days: 1)),
      ),
      _studentReport(studentId, middle, now),
    ]);
    return adapt.comparison(reports[0], reports[1]);
  }

  Future<Json> getParentWeeklySummary() async =>
      adapt.weeklySummary(await _api.get(ApiConstants.parentWeeklySummary));

  Future<void> submitFeedback({
    required String category,
    required String message,
  }) async {
    await _api.post(
      ApiConstants.feedback,
      data: {'category': category, 'message': message},
    );
  }

  // ─── Academic year and classes ──────────────────────────
  Future<Json> getActiveAcademicYear() async {
    final response = await _api.get(ApiConstants.activeAcademicYear);
    final year = adapt.asJson(
      response.containsKey('data') ? response['data'] : response,
    );
    if (year['id'] == null) {
      throw ApiException(message: 'No academic year is active yet.');
    }
    return year;
  }

  Future<String> _activeYearId() async =>
      (await getActiveAcademicYear())['id'] as String;

  Future<List<Json>> getMyClassOfferings(String academicYearId) async =>
      (await _list(ApiConstants.classOfferingsMine, {
        'academicYearId': academicYearId,
      })).map(adapt.classOffering).toList();

  Future<List<Json>> getMyClasses() async =>
      getMyClassOfferings(await _activeYearId());

  Future<List<Json>> getClassRoster(String classOfferingId) async {
    final response = await _api.get(ApiConstants.classRoster(classOfferingId));
    return adapt.asJsonList(response['students']);
  }

  // ─── Attendance ─────────────────────────────────────────
  Future<String?> _sessionId(String classOfferingId, String date) async {
    final sessions = await _list(ApiConstants.attendanceSessions, {
      'classOfferingId': classOfferingId,
    });
    for (final session in sessions) {
      if (session['date'] == date) return session['id'] as String;
    }
    return null;
  }

  /// Every enrolled student with the status already recorded on [date], if any.
  Future<List<Json>> getAttendanceRoster(
    String classOfferingId,
    String date,
  ) async {
    final roster = await getClassRoster(classOfferingId);
    final sessionId = await _sessionId(classOfferingId, date);
    final marks = sessionId == null
        ? <Json>[]
        : await _list(ApiConstants.attendanceMarks(sessionId));
    final statusByStudent = {
      for (final mark in marks) mark['studentId']: mark['status'],
    };
    return [
      for (final student in roster)
        {...student, 'status': statusByStudent[student['studentId']]},
    ];
  }

  Future<void> submitAttendance(
    String classOfferingId,
    String date,
    Map<String, String> statusByStudent,
  ) async {
    var sessionId = await _sessionId(classOfferingId, date);
    sessionId ??=
        (await _api.post(
              ApiConstants.attendanceSessions,
              data: {'classOfferingId': classOfferingId, 'date': date},
            ))['id']
            as String;
    await _api.put(
      ApiConstants.attendanceMarks(sessionId),
      data: {
        'marks': [
          for (final entry in statusByStudent.entries)
            {'studentId': entry.key, 'status': entry.value},
        ],
      },
    );
  }

  Future<Json> getStudentAttendanceReport(String studentId) async =>
      adapt.childAttendance(
        await _api.get(ApiConstants.attendanceStudentReport(studentId)),
      );

  Future<Json> getClassAttendanceReport(String classOfferingId) async =>
      adapt.classAttendanceReport(
        await _api.get(ApiConstants.attendanceClassReport(classOfferingId)),
      );

  // ─── Calendar ───────────────────────────────────────────
  Future<List<Json>> getCalendarEvents() async => (await _list(
    ApiConstants.calendarEvents,
  )).map(adapt.calendarEvent).toList();

  Future<void> createCalendarEvent({
    required String title,
    required String type,
    required DateTime start,
    String description = '',
  }) async {
    final hasTime = start.hour != 0 || start.minute != 0;
    await _api.post(
      ApiConstants.calendarEvents,
      data: {
        'academicYearId': await _activeYearId(),
        'title': title,
        'type': type,
        'date': _day(start),
        if (hasTime) 'time': start.toIso8601String().substring(11, 16),
        if (description.isNotEmpty) 'description': description,
      },
    );
  }

  // ─── Announcements ─────────────────────────────────────
  Future<List<Json>> getAnnouncements() async => (await _list(
    ApiConstants.announcements,
  )).map(adapt.announcement).toList();

  Future<List<Json>> getAnnouncementsForMe() async => (await _list(
    ApiConstants.announcementsForMe,
  )).map(adapt.announcement).toList();

  Future<void> createAnnouncement({
    required String title,
    required String body,
    required String audience,
    String? classOfferingId,
    DateTime? publishAt,
  }) async {
    await _api.post(
      ApiConstants.announcements,
      data: {
        'academicYearId': await _activeYearId(),
        'title': title,
        'body': body,
        'audience': audience,
        'classOfferingId': ?classOfferingId,
        if (publishAt != null) 'publishAt': publishAt.toUtc().toIso8601String(),
      },
    );
  }

  // ─── Exams ──────────────────────────────────────────────
  Future<List<Json>> getExams() async {
    final exams = await _list(ApiConstants.exams);
    final offerings = {
      for (final o in await getMyClasses()) o['id'] as String: o,
    };
    return exams.map((e) => adapt.exam(e, offerings)).toList();
  }

  /// Creates the exam, attaches [questions] and optionally publishes it.
  Future<void> createExam({
    required String title,
    required String classOfferingId,
    required DateTime opensAt,
    required int durationMinutes,
    required List<({String questionId, int points})> questions,
    required bool publish,
  }) async {
    final yearId = await _activeYearId();
    final terms = await _list(ApiConstants.academicYearTerms(yearId));
    if (terms.isEmpty) {
      throw ApiException(message: 'The academic year has no terms yet.');
    }
    final day = _day(opensAt);
    final term = terms.firstWhere(
      (t) =>
          day.compareTo('${t['startDate']}') >= 0 &&
          day.compareTo('${t['endDate']}') <= 0,
      orElse: () => terms.last,
    );
    final created = await _api.post(
      ApiConstants.exams,
      data: {
        'title': title,
        'academicYearId': yearId,
        'classOfferingId': classOfferingId,
        'termId': term['id'],
        'opensAt': opensAt.toUtc().toIso8601String(),
        'closesAt': opensAt
            .add(Duration(minutes: durationMinutes + 60))
            .toUtc()
            .toIso8601String(),
        'durationMinutes': durationMinutes,
        'maxPoints': questions.fold<int>(0, (sum, q) => sum + q.points),
      },
    );
    final examId = created['id'] as String;
    if (questions.isNotEmpty) {
      await _api.post(
        ApiConstants.examQuestions(examId),
        data: {
          'items': [
            for (var i = 0; i < questions.length; i++)
              {
                'questionId': questions[i].questionId,
                'orderIndex': i,
                'points': questions[i].points,
              },
          ],
        },
      );
    }
    if (publish) await _api.post(ApiConstants.examPublish(examId));
  }

  Future<List<Json>> getExamAttempts(String examId) async {
    final response = await _api.get(ApiConstants.examAttempts(examId));
    final exams = await _list(ApiConstants.exams);
    final exam = exams.firstWhere(
      (e) => e['id'] == examId,
      orElse: () => <String, dynamic>{},
    );
    return adapt.examAttempts(response, (exam['maxPoints'] as num?) ?? 100);
  }

  Future<List<Json>> getExamRoster(String examId) async {
    final response = await _api.get(ApiConstants.examStudents(examId));
    return adapt.asJsonList(response['students']);
  }

  Future<void> controlAttempt(
    String attemptId,
    String action, {
    String? message,
  }) async {
    await _api.post(
      ApiConstants.attemptControl(attemptId),
      data: {'action': action, 'message': ?message},
    );
  }

  // ─── Questions bank ─────────────────────────────────────
  Future<List<Json>> getQuestions({String? subjectId}) async => (await _list(
    ApiConstants.questions,
    subjectId == null ? null : {'subjectId': subjectId},
  )).map(adapt.question).toList();

  Future<String> createQuestion({
    required String type,
    required String stem,
    required String subjectId,
    List<String>? options,
    String? answerKey,
  }) async {
    final created = await _api.post(
      ApiConstants.questions,
      data: {
        'type': type,
        'stem': stem,
        'subjectId': subjectId,
        if (options != null) 'optionsJson': jsonEncode(options),
        'answerKey': ?answerKey,
      },
    );
    return created['id'] as String;
  }

  // ─── Grading ────────────────────────────────────────────
  Future<void> gradeAttempt(String attemptId, num score) async {
    await _api.post(
      ApiConstants.attemptGrade(attemptId),
      data: {'score': score},
    );
  }

  Future<void> releaseAttempt(String attemptId) async {
    await _api.post(ApiConstants.attemptRelease(attemptId));
  }

  // ─── Notifications ──────────────────────────────────────
  Future<List<Json>> getNotifications() async => (await _list(
    ApiConstants.notifications,
  )).map(adapt.notification).toList();

  Future<void> markNotificationRead(String id) async {
    await _api.patch(ApiConstants.notificationRead(id));
  }

  Future<void> markAllNotificationsRead() async {
    await _api.post(ApiConstants.notificationsReadAll);
  }

  // ─── Chat / Conversations ──────────────────────────────
  Future<List<Json>> getConversations() async {
    final me = await _currentUserId();
    return (await _list(
      ApiConstants.conversations,
    )).map((c) => adapt.conversation(c, me)).toList();
  }

  Future<void> createGroupConversation({
    required String title,
    required List<String> memberIds,
    String description = '',
    String? classOfferingId,
  }) async {
    await _api.post(
      ApiConstants.conversations,
      data: {
        'type': 'group',
        'title': title,
        'memberIds': memberIds,
        if (description.isNotEmpty) 'description': description,
        'classOfferingId': ?classOfferingId,
      },
    );
  }

  Future<List<Json>> getMessages(String conversationId) async {
    final response = await _api.get(
      ApiConstants.conversationMessages(conversationId),
    );
    return adapt.asJsonList(response['messages']).map(adapt.message).toList();
  }

  Future<void> sendMessage(String conversationId, String text) async {
    await _api.post(
      ApiConstants.conversationMessages(conversationId),
      data: {'text': text},
    );
  }

  // ─── Settings and profile ───────────────────────────────
  Future<Json> getUserSettings() async =>
      adapt.decodeSettings(await _api.get(ApiConstants.userSettings));

  Future<void> updateUserSettings(Json changes) async {
    final merged = {...await getUserSettings(), ...changes};
    await _api.patch(
      ApiConstants.userSettings,
      data: {'settingsJson': jsonEncode(merged)},
    );
  }

  Future<void> changePassword(String currentPassword, String newPassword) =>
      _api.changePassword(currentPassword, newPassword);

  Future<Json> updateProfile(Json data) =>
      _api.patch(ApiConstants.updateProfile, data: data);

  Future<Json> getStudentPerformance(String studentId) async =>
      adapt.studentPerformance(
        await _api.get(ApiConstants.studentPerformance(studentId)),
      );

  Future<Json> getStudentProfile(String studentId) =>
      _api.get(ApiConstants.studentProfile(studentId));

  /// Upload profile image and return uploaded file id.
  Future<String> uploadProfileImage(dynamic file) async {
    List<int> bytes;
    var filename = 'profile.jpg';

    if (file is XFile) {
      bytes = await file.readAsBytes();
      if (file.name.isNotEmpty) filename = file.name;
    } else {
      bytes = await file.readAsBytes();
      final dynamic path = file.path;
      if (path is String && path.trim().isNotEmpty) {
        final last = path.split(RegExp(r'[\\/]')).last;
        if (last.isNotEmpty) filename = last;
      }
    }

    final response = await _api.post(
      ApiConstants.filesUpload,
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
    );
    final id = response['id'] ?? response['fileId'];
    if (id is String && id.isNotEmpty) return id;
    throw ApiException(
      message: 'Upload succeeded but no file id was returned.',
    );
  }
}
