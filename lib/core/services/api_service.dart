import 'feature_flags.dart';
import '../network/api_client.dart';
import '../constants/api_constants.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

class ConversationMessagesPage {
  final List<dynamic> messages;
  final bool hasMore;
  final String? nextCursor;

  const ConversationMessagesPage({
    required this.messages,
    required this.hasMore,
    this.nextCursor,
  });
}

/// Centralized service wrapping all backend API calls.
class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  final ApiClient _api = ApiClient();

  // ─── Dashboard ──────────────────────────────────────────
  Future<Map<String, dynamic>> getTeacherDashboard() =>
      _api.get(ApiConstants.dashboardTeacher);

  Future<Map<String, dynamic>> getParentDashboard() =>
      _api.get(ApiConstants.dashboardParent);

  Future<Map<String, dynamic>> getChildSummary(String studentId) =>
      _api.get(ApiConstants.childSummary(studentId));

  // ─── Academic year ──────────────────────────────────────
  Future<Map<String, dynamic>> getActiveAcademicYear() =>
      _api.get(ApiConstants.activeAcademicYear);

  Future<List<dynamic>> getAcademicYearTerms(String yearId) =>
      _api.getList('/academic-years/$yearId/terms');

  // ─── Class offerings ────────────────────────────────────
  Future<List<dynamic>> getMyClassOfferings(String academicYearId) =>
      _api.getList(
        ApiConstants.classOfferingsMine,
        queryParameters: {'academicYearId': academicYearId},
      );

  Future<Map<String, dynamic>> getClassOffering(String id) =>
      _api.get(ApiConstants.classOffering(id));

  // ─── Attendance ─────────────────────────────────────────
  Future<List<dynamic>> getAttendanceSessions({
    required String classOfferingId,
  }) => _api.getList(
    ApiConstants.attendanceSessions,
    queryParameters: {'classOfferingId': classOfferingId},
  );

  Future<Map<String, dynamic>> createAttendanceSession({
    required String classOfferingId,
    required String date,
  }) => _api.post(
    ApiConstants.attendanceSessions,
    data: {'classOfferingId': classOfferingId, 'date': date},
  );

  Future<Map<String, dynamic>> saveAttendanceMarks(
    String sessionId,
    List<Map<String, dynamic>> marks,
  ) =>
      _api.put(ApiConstants.attendanceMarks(sessionId), data: {'marks': marks});

  Future<List<dynamic>> getAttendanceMarks(String sessionId) =>
      _api.getList(ApiConstants.attendanceMarks(sessionId));

  Future<Map<String, dynamic>> getStudentAttendanceReport(String studentId) =>
      _api.get(ApiConstants.attendanceStudentReport(studentId));

  /// Real API only: Get student attendance report without mock fallback.
  Future<Map<String, dynamic>> getStudentAttendanceReportReal(
    String studentId,
  ) => _api.get(ApiConstants.attendanceStudentReport(studentId));

  Future<Map<String, dynamic>> getStudentAttendanceByDay(
    String studentId,
    String date,
  ) => _api.get(ApiConstants.attendanceStudentByDay(studentId, date));

  Future<Map<String, dynamic>> getClassAttendanceReport(
    String classOfferingId,
  ) => _api.get(ApiConstants.attendanceClassReport(classOfferingId));

  Future<Map<String, dynamic>> getClassAttendanceAnalytics(
    String classOfferingId,
  ) => _api.get('/reports/attendance/class/$classOfferingId/analytics');

  Future<List<dynamic>> getMyAttendanceSessions() =>
      _api.getList('/attendance-sessions/my');

  // ─── Calendar ───────────────────────────────────────────
  Future<List<dynamic>> getCalendarEvents({
    String? from,
    String? to,
    String? academicYearId,
    String? classOfferingId,
  }) => _api.getList(
    ApiConstants.calendarEvents,
    queryParameters: {
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (academicYearId != null) 'academicYearId': academicYearId,
      if (classOfferingId != null) 'classOfferingId': classOfferingId,
    },
  );

  Future<Map<String, dynamic>> createCalendarEvent(
    Map<String, dynamic> data,
  ) async {
    // Get active academic year
    final yearData = await getActiveAcademicYear();
    final yearId = (yearData['id'] ?? yearData['data']?['id']) as String?;

    if (yearId == null || yearId.isEmpty) {
      throw Exception('Active academic year is required');
    }

    return _api.post(
      ApiConstants.calendarEvents,
      data: {
        'academicYearId': yearId,
        'title': data['title'],
        'date': data['date'],
        'time': data['time'],
        'type': data['type'] ?? 'other',
        'description': data['description'],
        if (data['classOfferingId'] != null)
          'classOfferingId': data['classOfferingId'],
      },
    );
  }

  Future<Map<String, dynamic>> updateCalendarEvent(
    String id,
    Map<String, dynamic> data,
  ) => _api.patch('${ApiConstants.calendarEvents}/$id', data: data);

  // ─── Announcements ─────────────────────────────────────
  Future<List<dynamic>> getAnnouncements({Map<String, dynamic>? filters}) =>
      _api.getList(ApiConstants.announcements, queryParameters: filters);

  Future<List<dynamic>> getAnnouncementsForMe() =>
      _api.getList(ApiConstants.announcementsForMe);

  Future<Map<String, dynamic>> createAnnouncement(Map<String, dynamic> data) =>
      _api.post(ApiConstants.announcements, data: data);

  Future<Map<String, dynamic>> updateAnnouncement(
    String id,
    Map<String, dynamic> data,
  ) => _api.patch('${ApiConstants.announcements}/$id', data: data);

  // ─── Exams ──────────────────────────────────────────────
  Future<List<dynamic>> getExams({Map<String, dynamic>? filters}) =>
      _api.getList(ApiConstants.exams, queryParameters: filters);

  Future<Map<String, dynamic>> createExam(Map<String, dynamic> data) =>
      _api.post(ApiConstants.exams, data: data);

  Future<Map<String, dynamic>> updateExam(
    String id,
    Map<String, dynamic> data,
  ) => _api.patch(ApiConstants.exam(id), data: data);

  Future<Map<String, dynamic>> publishExam(String examId) =>
      _api.post(ApiConstants.examPublish(examId));

  Future<List<dynamic>> getExamQuestions(String examId) =>
      _api.getList(ApiConstants.examQuestions(examId));

  Future<Map<String, dynamic>> addExamQuestions(
    String examId,
    List<String> questionIds,
  ) => _api.post(ApiConstants.examQuestions(examId), data: questionIds);

  Future<List<dynamic>> getExamAttempts(String examId) =>
      _api.getList(ApiConstants.examAttempts(examId));

  Future<Map<String, dynamic>> createAssignment({
    required String classOfferingId,
    required String title,
    required String submissionType,
    required String deadline,
    String? description,
    num? maxScore,
    String? termId,
  }) => _api.post(
    '/assignments',
    data: {
      'classOfferingId': classOfferingId,
      'title': title,
      'submissionType': submissionType,
      'deadline': deadline,
      if (description != null) 'description': description,
      if (maxScore != null) 'maxScore': maxScore,
      if (termId != null) 'termId': termId,
    },
  );

  Future<Map<String, dynamic>> updateAssignment(
    String assignmentId,
    Map<String, dynamic> data,
  ) => _api.patch(ApiConstants.assignmentById(assignmentId), data: data);

  Future<void> deleteAssignment(String assignmentId) async {
    await (() async {
      await _api.delete(ApiConstants.assignmentById(assignmentId));
      return true;
    })();
  }

  Future<void> publishAssignment(String assignmentId) async {
    await (() async {
      await _api.post('${ApiConstants.assignmentById(assignmentId)}/publish');
      return true;
    })();
  }

  Future<void> unpublishAssignment(String assignmentId) async {
    await (() async {
      await _api.post('${ApiConstants.assignmentById(assignmentId)}/unpublish');
      return true;
    })();
  }

  Future<List<dynamic>> getAssignmentSubmissions(String assignmentId) =>
      _api.getList('/assignments/$assignmentId/submissions');

  Future<void> gradeSubmission(
    String submissionId, {
    num? score,
    String? feedback,
  }) async {
    await (() async {
      await _api.post(
        '/assignments/submissions/$submissionId/grade',
        data: {
          if (score != null) 'score': score,
          if (feedback != null) 'feedback': feedback,
        },
      );
      return true;
    })();
  }

  Future<void> releaseSubmission(String submissionId) async {
    await (() async {
      await _api.post('/assignments/submissions/$submissionId/release');
      return true;
    })();
  }

  Future<Map<String, dynamic>> releaseAllSubmissions(String assignmentId) =>
      _api.post('/assignments/$assignmentId/release-all');

  // ─── Questions bank ─────────────────────────────────────
  Future<List<dynamic>> getQuestions({String? subjectId}) => _api.getList(
    ApiConstants.questions,
    queryParameters: subjectId != null ? {'subjectId': subjectId} : null,
  );

  Future<Map<String, dynamic>> createQuestion(Map<String, dynamic> data) =>
      _api.post(ApiConstants.questions, data: data);

  // ─── Attempts / grading ─────────────────────────────────
  Future<Map<String, dynamic>> getAttemptForGrader(String attemptId) =>
      _api.get(ApiConstants.attemptForGrader(attemptId));

  Future<Map<String, dynamic>> gradeAttempt(
    String attemptId,
    Map<String, dynamic> data,
  ) => _api.post(ApiConstants.attemptGrade(attemptId), data: data);

  Future<Map<String, dynamic>> releaseAttempt(String attemptId) =>
      _api.post(ApiConstants.attemptRelease(attemptId));

  Future<Map<String, dynamic>> getAttemptResult(String attemptId) =>
      _api.get(ApiConstants.attemptResult(attemptId));

  // ─── Notifications ──────────────────────────────────────
  Future<List<dynamic>> getNotifications() =>
      _api.getList(ApiConstants.notifications);

  Future<void> broadcastNotification({
    required String title,
    required String body,
    required String audience,
    String? classOfferingId,
  }) async {
    await (() async {
      await _api.post(
        '/notifications/broadcast',
        data: {
          'title': title,
          'body': body,
          'audience': audience,
          if (classOfferingId != null) 'classOfferingId': classOfferingId,
        },
      );
      return true;
    })();
  }

  Future<void> markNotificationRead(String id) async {
    await (() async {
      await _api.patch(ApiConstants.notificationRead(id));
      return true;
    })();
  }

  Future<void> markNotificationUnread(String id) async {
    await (() async {
      await _api.patch(ApiConstants.notificationUnread(id));
      return true;
    })();
  }

  Future<void> markAllNotificationsRead() async {
    await (() async {
      await _api.post(ApiConstants.notificationsReadAll);
      return true;
    })();
  }

  // ─── Chat / Conversations ──────────────────────────────
  Future<List<dynamic>> getConversations() =>
      _api.getList(ApiConstants.conversations);

  Future<Map<String, dynamic>> createConversation(Map<String, dynamic> data) =>
      _api.post(ApiConstants.conversations, data: data);

  Future<Map<String, dynamic>> initiateDirectChat(String targetUserId) =>
      _api.post(
        ApiConstants.conversationsInitiate,
        data: {'targetUserId': targetUserId},
      );

  Future<Map<String, dynamic>> getConversation(String id) =>
      _api.get(ApiConstants.conversation(id));

  Future<ConversationMessagesPage> getMessages(String conversationId) =>
      (() async {
        final response = await _api.get(
          ApiConstants.conversationMessages(conversationId),
        );
        final rawMessages = response['messages'] ?? response['data'];
        final List<dynamic> messages = rawMessages is List
            ? List<dynamic>.from(rawMessages)
            : <dynamic>[];
        return ConversationMessagesPage(
          messages: messages,
          hasMore: response['hasMore'] as bool? ?? false,
          nextCursor: response['nextCursor'] as String?,
        );
      })();

  Future<Map<String, dynamic>> sendMessage(
    String conversationId,
    Map<String, dynamic> data,
  ) => _api.post(ApiConstants.conversationMessages(conversationId), data: data);

  // ─── Settings ───────────────────────────────────────────
  Future<Map<String, dynamic>> getUserSettings() =>
      _api.get(ApiConstants.userSettings);

  Future<Map<String, dynamic>> updateUserSettings(Map<String, dynamic> data) =>
      _api.patch(ApiConstants.userSettings, data: data);

  /// Change user password
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    await (() async {
      await _api.post(
        ApiConstants.changePassword,
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
      return true;
    })();
  }

  /// Update user profile
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    return await (() async {
      final response = await _api.patch(ApiConstants.updateProfile, data: data);
      return response;
    })(); // Return the input data as mock response
  }

  /// Upload profile image and return uploaded file id.
  Future<String> uploadProfileImage(dynamic file) async {
    if (!FeatureFlags.useRealApi) {
      return 'mock-profile-image-file-id';
    }

    try {
      List<int> bytes;
      String filename = 'profile.jpg';

      if (file is XFile) {
        bytes = await file.readAsBytes();
        if (file.name.isNotEmpty) {
          filename = file.name;
        }
      } else {
        final dynamic readAsBytes = file.readAsBytes;
        if (readAsBytes is! Function) {
          throw Exception('Selected image cannot be read.');
        }
        bytes = await readAsBytes();
        final dynamic rawPath = file.path;
        if (rawPath is String && rawPath.trim().isNotEmpty) {
          final segments = rawPath.split(RegExp(r'[\\/]'));
          final last = segments.isNotEmpty ? segments.last : '';
          if (last.isNotEmpty) {
            filename = last;
          }
        }
      }

      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });

      final response = await _api.post(
        ApiConstants.filesUpload,
        data: formData,
      );

      final topLevelId = response['id'];
      if (topLevelId is String && topLevelId.isNotEmpty) return topLevelId;

      final fileId = response['fileId'];
      if (fileId is String && fileId.isNotEmpty) return fileId;

      final nestedData = response['data'];
      if (nestedData is Map<String, dynamic>) {
        final nestedId = nestedData['id'];
        if (nestedId is String && nestedId.isNotEmpty) return nestedId;

        final nestedFileId = nestedData['fileId'];
        if (nestedFileId is String && nestedFileId.isNotEmpty) {
          return nestedFileId;
        }
      }

      throw Exception('Upload succeeded but file id was not returned.');
    } catch (e) {
      rethrow;
    }
  }

  // ─── Feedback ───────────────────────────────────────────
  Future<Map<String, dynamic>> submitFeedback(Map<String, dynamic> data) =>
      _api.post(ApiConstants.feedback, data: data);

  Future<List<dynamic>> getMyFeedback() =>
      _api.getList(ApiConstants.feedbackMine);

  // ─── Reports ────────────────────────────────────────────
  Future<Map<String, dynamic>> getStudentPerformance(String studentId) =>
      _api.get(ApiConstants.studentPerformance(studentId));

  Future<Map<String, dynamic>> getStudentMastery(String studentId) =>
      _api.get(ApiConstants.studentMastery(studentId));

  Future<Map<String, dynamic>> getStudentCompare(
    String studentId, {
    Map<String, dynamic>? params,
  }) =>
      _api.get(ApiConstants.studentCompare(studentId), queryParameters: params);

  Future<Map<String, dynamic>> getParentWeeklySummary() =>
      _api.get(ApiConstants.parentWeeklySummary);

  // ─── Student profiles ──────────────────────────────────
  Future<Map<String, dynamic>> getStudentProfile(String userId) =>
      _api.get(ApiConstants.studentProfile(userId));

  Future<Map<String, dynamic>> getMyHomeroomClass() =>
      _api.get('/homeroom/my-class');

  // ─── Gamification ──────────────────────────────────────
  Future<List<dynamic>> getStudentBadges(String studentId) =>
      _api.getList(ApiConstants.studentBadges(studentId));

  Future<Map<String, dynamic>> awardBadge(String userId, String badgeId) =>
      _api.post('/gamification/users/$userId/badges/$badgeId');

  // ─── AI ─────────────────────────────────────────────────
  Future<Map<String, dynamic>> getAiLearningPath(String studentId) =>
      _api.get(ApiConstants.aiLearningPath(studentId));

  Future<Map<String, dynamic>> getStudentTermReportCard(
    String studentId,
    String termId,
  ) => _api.get('/report-cards/student/$studentId/term/$termId');

  Future<Map<String, dynamic>> getStudentYearlyReportCard(
    String studentId,
    String academicYearId,
  ) => _api.get(
    '/report-cards/student/$studentId/academic-year/$academicYearId',
  );

  Future<Map<String, dynamic>> getAiWeeklySummary(String studentId) =>
      _api.get(ApiConstants.aiWeeklySummary(studentId));

  Future<Map<String, dynamic>> getAiEngagement(String studentId) =>
      _api.get(ApiConstants.aiEngagement(studentId));

  /// Send message to AI tutor chat.
  Future<Map<String, dynamic>> postAiChatMessage({
    required String studentId,
    required String message,
    int? gradeLevel,
  }) => (() async {
    final response = await _api.post(
      ApiConstants.aiChat,
      data: {
        'student_id': studentId,
        'message': message,
        if (gradeLevel != null) 'grade_level': gradeLevel,
      },
    );
    return Map<String, dynamic>.from(response);
  })();

  /// Read AI tutor chat history for a student.
  Future<Map<String, dynamic>> getAiChatHistory(
    String studentId, {
    int limit = 20,
  }) => _api.get(
    ApiConstants.aiChatHistory(studentId),
    queryParameters: {'limit': limit.toString()},
  );

  /// Get weak topics for a student in a subject.
  Future<Map<String, dynamic>> getAiWeakTopics(
    String studentId,
    String subjectId,
  ) => _api.get(ApiConstants.aiWeakTopics(studentId, subjectId));

  Future<Map<String, dynamic>> getChildUpcoming(String studentId) =>
      _api.get('/parent-students/children/$studentId/upcoming');

  Future<dynamic> globalSearch(String query) =>
      _api.get('/search', queryParameters: {'q': query});

  Future<Map<String, dynamic>> getStudentSyncStatus() =>
      _api.get(ApiConstants.studentSyncStatus);

  Future<Map<String, dynamic>> triggerStudentSync() =>
      _api.post(ApiConstants.studentSyncTrigger);

  // ═══════════════════════════════════════════════════════
  // ─── PARENT-SPECIFIC ENDPOINTS ─────────────────────────
  // ═══════════════════════════════════════════════════════

  /// Get list of children linked to current parent
  Future<List<dynamic>> getMyChildren() =>
      _api.getList(ApiConstants.myChildren);

  /// Real API only: Get children linked to current parent without mock fallback.
  Future<List<dynamic>> getMyChildrenReal() =>
      _api.getList(ApiConstants.myChildren);

  /// Get child enrollments (classes)
  Future<List<dynamic>> getChildEnrollments(String studentId) =>
      _api.getList(ApiConstants.childEnrollments(studentId));

  /// Get child goals
  Future<List<dynamic>> getChildGoals(String studentId) =>
      _api.getList(ApiConstants.childGoals(studentId));

  /// Get parent-specific notifications
  Future<List<dynamic>> getParentNotifications({bool? unreadOnly}) =>
      _api.getList(
        ApiConstants.notifications,
        queryParameters: unreadOnly != null ? {'unreadOnly': unreadOnly} : null,
      );

  /// Get parent-specific announcements
  Future<List<dynamic>> getParentAnnouncements() =>
      _api.getList(ApiConstants.announcementsForMe);

  /// Get child performance report
  Future<Map<String, dynamic>> getChildPerformanceReport(String studentId) =>
      _api.get(ApiConstants.studentPerformance(studentId));

  /// Get period comparison report
  Future<Map<String, dynamic>> getPeriodComparisonReport(
    String studentId, {
    required String period1Start,
    required String period1End,
    required String period2Start,
    required String period2End,
  }) => _api.get(
    ApiConstants.studentCompare(studentId),
    queryParameters: {
      'period1Start': period1Start,
      'period1End': period1End,
      'period2Start': period2Start,
      'period2End': period2End,
    },
  );

  /// Get weekly parent summary
  Future<Map<String, dynamic>> getWeeklyParentSummary({
    String? childStudentId,
  }) => _api.get(
    ApiConstants.parentWeeklySummary,
    queryParameters: childStudentId != null
        ? {'childStudentId': childStudentId}
        : null,
  );

  /// Get parent calendar events
  Future<List<dynamic>> getParentCalendarEvents({
    String? from,
    String? to,
    String? academicYearId,
    String? classOfferingId,
  }) => _api.getList(
    ApiConstants.calendarEvents,
    queryParameters: {
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (academicYearId != null) 'academicYearId': academicYearId,
      if (classOfferingId != null) 'classOfferingId': classOfferingId,
    },
  );

  /// Get student detail (profile + classes + teachers)
  Future<Map<String, dynamic>> getStudentDetail(String studentUserId) =>
      _api.get(ApiConstants.studentDetail(studentUserId));

  /// Get comprehensive student report (weekly/monthly/custom)
  Future<Map<String, dynamic>> getStudentReport(
    String studentId, {
    String periodType = 'monthly',
    String? startDate,
    String? endDate,
  }) => _api.get(
    ApiConstants.studentReport(studentId),
    queryParameters: {
      'periodType': periodType,
      if (startDate != null) 'startDate': startDate,
      if (endDate != null) 'endDate': endDate,
    },
  );

  /// Get teachers for a student
  Future<Map<String, dynamic>> getStudentTeachers(String studentId) =>
      _api.get(ApiConstants.studentTeachers(studentId));

  /// Get enrollments for a class offering (teacher use)
  Future<List<dynamic>> getClassEnrollments(String classOfferingId) =>
      _api.getList(
        ApiConstants.enrollments,
        queryParameters: {'classOfferingId': classOfferingId},
      );

  /// Get students in a class with enriched data (NEW endpoint)
  Future<Map<String, dynamic>> getClassStudents(String classOfferingId) =>
      _api.get(ApiConstants.classStudents(classOfferingId));

  /// Get parents linked to a student (teacher use)
  Future<List<dynamic>> getParentsForStudent(String studentId) =>
      _api.getList(ApiConstants.parentsForStudent(studentId));

  /// Get my subjects (student)
  Future<List<dynamic>> getMySubjects() =>
      _api.getList(ApiConstants.mySubjects);

  /// Get child's subjects (parent)
  Future<List<dynamic>> getChildSubjects(String studentId) =>
      _api.getList(ApiConstants.childSubjects(studentId));

  /// Get grades by subject
  Future<Map<String, dynamic>> getGradesBySubject(
    String studentId,
    String subjectId,
  ) => _api.get(ApiConstants.gradesBySubject(studentId, subjectId));

  /// Get attendance by subject
  Future<Map<String, dynamic>> getAttendanceBySubject(
    String studentId,
    String subjectId,
  ) => _api.get(ApiConstants.attendanceBySubject(studentId, subjectId));

  /// Get child's conversations (parent)
  Future<List<dynamic>> getChildConversations(String studentId) =>
      _api.getList(ApiConstants.childConversations(studentId));

  /// Get child's conversation messages (parent)
  Future<Map<String, dynamic>> getChildConversationMessages(
    String studentId,
    String convId, {
    int limit = 50,
    int skip = 0,
  }) => _api.get(
    ApiConstants.childConversationMessages(studentId, convId),
    queryParameters: {'limit': limit.toString(), 'skip': skip.toString()},
  );

  /// Search users (for messaging)
  Future<List<dynamic>> searchUsers({String? role, String? q}) => _api.getList(
    ApiConstants.usersSearch,
    queryParameters: {if (role != null) 'role': role, if (q != null) 'q': q},
  );

  /// Initiate conversation with a user
  Future<Map<String, dynamic>> initiateConversation(String targetUserId) =>
      _api.post(
        ApiConstants.conversationsInitiate,
        data: {'targetUserId': targetUserId},
      );

  /// Get messages from conversation
  Future<List<dynamic>> getConversationMessages(
    String conversationId, {
    int? limit,
    int? skip,
  }) => _api.getList(
    ApiConstants.conversationMessages(conversationId),
    queryParameters: {
      if (limit != null) 'limit': limit.toString(),
      if (skip != null) 'skip': skip.toString(),
    },
  );

  /// Get conversation members
  Future<List<dynamic>> getConversationMembers(String conversationId) =>
      _api.getList(ApiConstants.conversationMembers(conversationId));

  /// Get conversation media
  Future<List<dynamic>> getConversationMedia(String conversationId) =>
      _api.getList(ApiConstants.conversationMedia(conversationId));

  /// Block a user
  Future<void> blockUser(String userId) async {
    await (() async {
      await _api.post(ApiConstants.blockUser(userId));
      return true;
    })();
  }

  /// Unblock a user
  Future<void> unblockUser(String userId) async {
    await (() async {
      await _api.delete(ApiConstants.blockUser(userId));
      return true;
    })();
  }

  /// Get full child dashboard (grades, attendance, upcoming)
  Future<Map<String, dynamic>> getChildDashboard(String studentId) =>
      _api.get(ApiConstants.childDashboard(studentId));

  /// Get blocked users list
  Future<List<dynamic>> getBlockedUsers() => _api.getList('/blocked-users');

  /// Get AI at-risk students for a subject
  Future<List<dynamic>> getAiAtRiskStudents(String subjectId) =>
      _api.getList(ApiConstants.aiAtRiskStudents(subjectId));

  /// Get AI recommendations for a student
  Future<Map<String, dynamic>> getAiRecommendations(
    String studentId, {
    String? subjectId,
    int? limit,
  }) => (() async {
    final response = await _api.get(
      ApiConstants.aiRecommendations(studentId),
      queryParameters: {
        if (subjectId != null) 'subjectId': subjectId,
        if (limit != null) 'limit': limit.toString(),
      },
    );
    return Map<String, dynamic>.from(response);
  })();

  /// Get AI topic class performance for a subject
  Future<List<dynamic>> getAiClassPerformance(String subjectId) =>
      _api.getList(ApiConstants.aiClassPerformance(subjectId));

  /// Send prompt to AI feedback assistant
  Future<Map<String, dynamic>> postAiFeedbackAssistant(
    String contextText,
    String audience,
  ) => (() async {
    final response = await _api.post(
      ApiConstants.aiFeedbackAssistant,
      data: {'context': contextText, 'audience': audience},
    );
    return Map<String, dynamic>.from(response);
  })();

  /// Delete an announcement
  Future<void> deleteAnnouncement(String id) async {
    await (() async {
      await _api.delete('/announcements/$id');
      return true;
    })();
  }

  /// Delete a calendar event
  Future<void> deleteCalendarEvent(String id) async {
    await (() async {
      await _api.delete('/calendar-events/$id');
      return true;
    })();
  }

  /// Add member to conversation
  Future<void> addConversationMember(
    String conversationId,
    String userId,
  ) async {
    await (() async {
      await _api.post(
        '/conversations/$conversationId/members',
        data: {
          'userIds': [userId],
        },
      );
      return true;
    })();
  }

  /// Remove member from conversation
  Future<void> removeConversationMember(
    String conversationId,
    String userId,
  ) async {
    await (() async {
      await _api.delete('/conversations/$conversationId/members/$userId');
      return true;
    })();
  }

  // ─── Chat: Presence & Paginated messages ────────────────────────────────

  /// Get online presence for a list of users.
  /// Backend: GET /users/presence?userIds=id1,id2,...
  Future<Map<String, dynamic>> getUserPresence(List<String> userIds) =>
      (() async {
        final csv = userIds.join(',');
        final response = await _api.get(
          '/users/presence',
          queryParameters: {'userIds': csv},
        );
        return Map<String, dynamic>.from(response);
      })();

  /// Get messages from a conversation with cursor pagination.
  /// Backend: GET /conversations/:id/messages?before=<cursor>&limit=<n>
  Future<ConversationMessagesPage> getConversationMessagesPaginated(
    String conversationId, {
    String? before,
    int limit = 50,
  }) => (() async {
    final response = await _api.get(
      '/conversations/$conversationId/messages',
      queryParameters: {
        'limit': limit.toString(),
        if (before != null) 'before': before,
      },
    );
    final rawMessages = response['messages'] ?? response['data'];
    final List<dynamic> messages = rawMessages is List
        ? List<dynamic>.from(rawMessages)
        : <dynamic>[];
    return ConversationMessagesPage(
      messages: messages,
      hasMore: response['hasMore'] as bool? ?? false,
      nextCursor: response['nextCursor'] as String?,
    );
  })();

  /// Mark a specific message as read.
  /// Backend: POST /conversations/:id/messages/:msgId/read
  Future<void> markMessageRead(String conversationId, String messageId) async {
    await (() async {
      await _api.post(
        '/conversations/$conversationId/messages/$messageId/read',
      );
      return true;
    })();
  }

  /// Toggle an emoji reaction on a message.
  /// Backend: POST /conversations/:id/messages/:msgId/reactions  { emoji }
  Future<void> toggleReaction(
    String conversationId,
    String messageId,
    String emoji,
  ) async {
    await (() async {
      await _api.post(
        '/conversations/$conversationId/messages/$messageId/reactions',
        data: {'emoji': emoji},
      );
      return true;
    })();
  }

  /// Edit the text of a message the current user sent.
  /// Backend: PATCH /conversations/:id/messages/:msgId  { text }
  Future<void> editMessage(
    String conversationId,
    String messageId,
    String newText,
  ) async {
    await (() async {
      await _api.patch(
        '/conversations/$conversationId/messages/$messageId',
        data: {'text': newText},
      );
      return true;
    })();
  }

  /// Delete a message (soft-delete by the sender).
  /// Backend: DELETE /conversations/:id/messages/:msgId
  Future<void> deleteMessage(String conversationId, String messageId) async {
    await (() async {
      await _api.delete('/conversations/$conversationId/messages/$messageId');
      return true;
    })();
  }

  // ─── Teacher: Assignments & Feedback & Grades ───────────────────────────

  /// List all assignments created by the authenticated teacher.
  /// Backend: GET /assignments/teacher/mine
  Future<List<dynamic>> getTeacherAssignments({
    String? classOfferingId,
    String? termId,
  }) => _api.getList(
    '/assignments/teacher/mine',
    queryParameters: {
      if (classOfferingId != null) 'classOfferingId': classOfferingId,
      if (termId != null) 'termId': termId,
    },
  );

  /// List feedback directed at the authenticated teacher.
  /// Backend: GET /feedback/for-teacher
  Future<List<dynamic>> getTeacherFeedback() =>
      _api.getList('/feedback/for-teacher');

  /// Get all grade entries for a class offering, grouped by assessment title.
  /// Backend: GET /grades/class/:classOfferingId
  Future<Map<String, dynamic>> getClassGrades(
    String classOfferingId, {
    String? termId,
  }) => (() async {
    final response = await _api.get(
      '/grades/class/$classOfferingId',
      queryParameters: {if (termId != null) 'termId': termId},
    );
    return Map<String, dynamic>.from(response);
  })();

  Future<Map<String, dynamic>> createGradesBulk({
    required String classOfferingId,
    required String title,
    required String type,
    required num maxScore,
    required List<Map<String, dynamic>> entries,
    required String termId,
    String? note,
  }) => _api.post(
    '/grades/bulk',
    data: {
      'classOfferingId': classOfferingId,
      'title': title,
      'type': type,
      'maxScore': maxScore,
      'entries': entries,
      'termId': termId,
      if (note != null && note.isNotEmpty) 'note': note,
    },
  );

  Future<Map<String, dynamic>> getClassTermReportCard({
    required String gradeId,
    required String sectionId,
    required String termId,
  }) => _api.get('/report-cards/class/$gradeId/$sectionId/term/$termId');

  Future<void> releaseGradesGroup({
    required String classOfferingId,
    required String title,
  }) async {
    await (() async {
      await _api.post(
        '/grades/class/$classOfferingId/groups/release',
        data: {'title': title},
      );
      return true;
    })();
  }

  Future<void> deleteGradesGroup({
    required String classOfferingId,
    required String title,
  }) async {
    await (() async {
      await _api.delete(
        '/grades/class/$classOfferingId/groups',
        data: {'title': title},
      );
      return true;
    })();
  }

  Future<void> submitRemark({
    required String studentId,
    required String termId,
    String? remark,
    String? conductGrade,
  }) async {
    await (() async {
      await _api.post(
        '/report-cards/remarks',
        data: {
          'studentId': studentId,
          'termId': termId,
          if (remark != null) 'remark': remark,
          if (conductGrade != null) 'conductGrade': conductGrade,
        },
      );
      return true;
    })();
  }
}
