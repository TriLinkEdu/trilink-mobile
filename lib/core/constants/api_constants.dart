import 'package:flutter/foundation.dart';

enum ApiEnvironment { local, production, production2 }

class ApiConstants {
  ApiConstants._();

  static ApiEnvironment get environment {
    // API environment is selected at build time using:
    // --dart-define=API_ENV=production
    const env = String.fromEnvironment('API_ENV', defaultValue: 'local');
        switch (env.toLowerCase()) {
            case 'production':
                return ApiEnvironment.production;
            case 'production2':
                return ApiEnvironment.production2;
            default:
                return ApiEnvironment.local;
        }
  }

  // Single switch point for data source mode.
  // Keep true to use real backend APIs.
  // Set false to force mock repositories.
  static const bool useRealApi = true;

  static String get localBaseUrl {
    const explicitLocalHost = String.fromEnvironment(
      'API_LOCAL_HOST',
      defaultValue: '',
    );
    if (explicitLocalHost.isNotEmpty) {
      return 'http://$explicitLocalHost:4000/api';
    }

    if (kIsWeb) return 'http://localhost:4000/api';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:4000/api';
    }
    return 'http://localhost:4000/api';
  }

  static const String productionBaseUrl =
      'https://trilink-backend-ms68.onrender.com/api';
  static const String productionDocsUrl =
      'https://trilink-backend-ms68.onrender.com/api-docs';
  static const String production2BaseUrl =
      'https://trilink-backend-442323680557.us-central1.run.app/api';
  static const String production2DocsUrl =
      'https://trilink-backend-442323680557.us-central1.run.app/api-docs';

  // Optional override for special cases:
  // --dart-define=API_BASE_URL=...
  static String get baseUrl {
    const overrideUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );
    if (overrideUrl.isNotEmpty) return overrideUrl;

        switch (environment) {
            case ApiEnvironment.production:
                return productionBaseUrl;
            case ApiEnvironment.production2:
                return production2BaseUrl;
            case ApiEnvironment.local:
                return localBaseUrl;
        }
  }

    static String get docsUrl {
        switch (environment) {
            case ApiEnvironment.production:
                return productionDocsUrl;
            case ApiEnvironment.production2:
                return production2DocsUrl;
            case ApiEnvironment.local:
                return '$localBaseUrl/api-docs';
        }
    }

  // WebSocket base URL (no /api suffix — Socket.IO connects at root).
  // Keep https:// scheme: socket_io_client maps https:// → secure WebSocket
  // internally. Do NOT convert to wss:// as it breaks polling HTTP requests.
  static String get wsBaseUrl {
    final base = baseUrl;
    return base.endsWith('/api') ? base.substring(0, base.length - 4) : base;
  }

  // Base URL for file downloads (includes /api suffix).
  // Use with paths like /files/$id/download (NOT /api/files/...).
  static String get fileBaseUrl {
    const overrideUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );
    if (overrideUrl.isNotEmpty) {
      return overrideUrl;
    }
        switch (environment) {
            case ApiEnvironment.production:
                return productionBaseUrl;
            case ApiEnvironment.production2:
                return production2BaseUrl;
            case ApiEnvironment.local:
                return localBaseUrl;
        }
  }

  // Auth
  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';
  static const String me = '/auth/me';
  static const String changePassword = '/auth/change-password';

  // Users
  static const String updateProfile = '/users/me';
  static String userById(String userId) => '/users/$userId';
  static String userProfile(String userId) => '/users/$userId/profile';

  // Dashboard
  static const String dashboardTeacher = '/dashboard/teacher';
  static const String dashboardParent = '/dashboard/parent';
  static const String dashboardStudent = '/dashboard/student';
  static String childSummary(String studentId) =>
      '/dashboard/children/$studentId/summary';
  static String childDashboard(String studentId) =>
      '/dashboard/children/$studentId';

  // Academic years
  static const String activeAcademicYear = '/academic-years/active';

  // Class offerings
  static const String classOfferingsMine = '/class-offerings/mine';
  static String classOffering(String id) => '/class-offerings/$id';

  // Attendance
  static const String attendanceSessions = '/attendance-sessions';
  static const String attendanceSessionsMine = '/attendance-sessions/my';
  static String attendanceSession(String id) => '/attendance-sessions/$id';
  static String attendanceMarks(String sessionId) =>
      '/attendance-sessions/$sessionId/marks';
  static String attendanceMark(String markId) => '/attendance-marks/$markId';
  static String attendanceStudentReport(String studentId) =>
      '/reports/attendance/student/$studentId';
  static String attendanceStudentByDay(String studentId, String date) =>
      '/reports/attendance/student/$studentId/by-day?date=$date';
  static String attendanceClassReport(String classOfferingId) =>
      '/reports/attendance/class/$classOfferingId';
  static String attendanceClassAnalytics(String classOfferingId) =>
      '/reports/attendance/class/$classOfferingId/analytics';
  static String attendanceStudentByTerm(String studentId, String termId) =>
      '/reports/attendance/student/$studentId/term/$termId';

  // Calendar
  static const String calendarEvents = '/calendar-events';
  static String calendarEvent(String id) => '/calendar-events/$id';

  // Announcements
  static const String announcements = '/announcements';
  static const String announcementsForMe = '/announcements/for-me';

  // Exams
  static const String exams = '/exams';
  static String exam(String id) => '/exams/$id';
  static String examQuestions(String examId) => '/exams/$examId/questions';
  static String examPublish(String examId) => '/exams/$examId/publish';
  static String examAttempts(String examId) => '/exams/$examId/attempts';
  static String examResultsExport(String examId) =>
      '/exams/$examId/results/export';

  // Questions bank
  static const String questions = '/questions';

  // Assignments
  static const String assignments = '/assignments';
  static const String assignmentsMe = '/assignments/me';
  static String assignmentById(String id) => '/assignments/$id';
  static String assignmentPublish(String id) => '/assignments/$id/publish';
  static String assignmentUnpublish(String id) => '/assignments/$id/unpublish';
  static String assignmentSubmission(String id) =>
      '/assignments/$id/submissions';
  static String assignmentSubmissions(String id) =>
      '/assignments/$id/submissions';
  static String assignmentReleaseAll(String id) =>
      '/assignments/$id/release-all';
  static String assignmentSubmissionGrade(String submissionId) =>
      '/assignments/submissions/$submissionId/grade';
  static String assignmentSubmissionRelease(String submissionId) =>
      '/assignments/submissions/$submissionId/release';
  static String assignmentsForStudent(String studentId) =>
      '/assignments/student/$studentId';

  // Attempts
  static String attemptGrade(String id) => '/attempts/$id/grade';
  static String attemptRelease(String id) => '/attempts/$id/release';
  static String attemptForGrader(String id) => '/attempts/$id/for-grader';
  static String attemptResult(String id) => '/attempts/$id/result';
  static String attemptAnswers(String id) => '/attempts/$id/answers';
  static String attemptSubmit(String id) => '/attempts/$id/submit';

  // Notifications
  static const String notifications = '/notifications';
  static const String notificationsBroadcast = '/notifications/broadcast';
  static String notificationRead(String id) => '/notifications/$id/read';
  static String notificationUnread(String id) => '/notifications/$id/unread';
  static const String notificationsReadAll = '/notifications/read-all';

  // Chat
  static const String chatWsInfo = '/chat/ws-info';
  // Backend route: POST /chat/files/upload
  static const String chatUpload = '/chat/files/upload';
  static const String conversations = '/conversations';
  static const String conversationsInitiate = '/conversations/initiate';
  static String conversation(String id) => '/conversations/$id';
  static String conversationMessages(String id) =>
      '/conversations/$id/messages';
  static String conversationMembers(String id) => '/conversations/$id/members';
  static String conversationMember(String id, String userId) =>
      '/conversations/$id/members/$userId';
  static String conversationMedia(String id) => '/conversations/$id/media';
  // Message operations require conversation context in the path.
  static String messageReactions(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId/reactions';
  static String messageRead(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId/read';
  static String messageEdit(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId';
  static String messageReadReceipts(String id) => '/messages/$id/read-receipts';
  static const String usersSearch = '/users/search';
  static const String usersPresence = '/users/presence';
  static const String usersBlocked = '/users/blocked';
  static String blockUser(String userId) => '/users/$userId/block';
  static String chatInteractionProfile(String userId) =>
      '/users/$userId/interaction-profile';

  // Settings
  static const String userSettings = '/me/settings';
  static const String schoolSettings = '/school/settings';

  // Sync / Integrations
  static const String studentSyncStatus = '/sync/student/status';
  static const String studentSyncTrigger = '/sync/student/trigger';
  static const String integrationsSyncHints = '/integrations/sync-hints';
  static const String integrationsStatus = '/integrations/status';

  // Files
  static const String filesUpload = '/files/upload';
  static String fileDownload(String id) => '/files/$id/download';

  // Feedback
  static const String feedback = '/feedback';
  static const String feedbackMe = '/feedback/me';
  static const String feedbackMine = '/feedback/mine';
  static const String feedbackForTeacher = '/feedback/for-teacher';

  // Reports
  static String studentPerformance(String studentId) =>
      '/reports/students/$studentId/performance';
  static String studentCompare(String studentId) =>
      '/reports/students/$studentId/compare';
  static String studentMastery(String studentId) =>
      '/reports/students/$studentId/mastery';
  static String studentReport(String studentId) =>
      '/reports/students/$studentId/report';
  static String studentTeachers(String studentId) =>
      '/reports/students/$studentId/teachers';
  static const String parentWeeklySummary = '/reports/parent/weekly-summary';

  // Files
  static String file(String id) => '/files/$id';
  static String fileAccess(String id) => '/files/$id/access';

  // Gamification
  static const String gamificationBadges = '/gamification/badges';
  static const String gamificationHub = '/gamification/hub';
  static const String gamificationMyBadges = '/gamification/me/badges';
  static const String gamificationMyPoints = '/gamification/me/badge-points';
  static const String gamificationMyProgress = '/gamification/me/progress';
  static const String gamificationMyStreak = '/gamification/me/streak';
  static const String gamificationAchievements = '/gamification/achievements';
  static const String gamificationMyAchievements =
      '/gamification/my-achievements';
  static const String gamificationMyAchievementsProgress =
      '/gamification/my-achievements/progress';
  static const String gamificationMissions = '/gamification/me/missions';
  static String gamificationMissionComplete(String missionId) =>
      '/gamification/me/missions/$missionId/complete';
  static const String gamificationTeamChallenge =
      '/gamification/me/team-challenge';
  static const String gamificationQuizzes = '/gamification/quizzes';
  static String gamificationQuizById(String id) => '/gamification/quizzes/$id';
  static String gamificationQuizSubmit(String id) =>
      '/gamification/quizzes/$id/submit';
  static const String gamificationLeaderboardXp =
      '/gamification/leaderboard/xp';
  static const String gamificationLeaderboard =
      '/gamification/leaderboard/exam-average';
  static const String gamificationStreakLeaderboard =
      '/gamification/leaderboard/streaks';
  static String studentBadges(String studentId) =>
      '/gamification/students/$studentId/badges';

  // Student profiles
  static const String myProfile = '/student-profiles/me';
  static String studentProfile(String userId) => '/student-profiles/$userId';
  static String studentDetail(String userId) =>
      '/student-profiles/$userId/detail';

  // AI
  static String aiRecommendations(String studentId) =>
      '/ai/students/$studentId/recommendations';
  static String aiLearningPath(String studentId) =>
      '/ai/students/$studentId/learning-path';
  static const String aiFeedbackAssistant = '/ai/feedback-assistant';
  static String aiAtRiskStudents(String subjectId) =>
      '/ai/analytics/subject/$subjectId/at-risk';
  static String aiClassPerformance(String subjectId) =>
      '/ai/analytics/subject/$subjectId/class-performance';

  // Curriculum
  static const String curriculumSubjects = '/curriculum/me/subjects';
  static String curriculumTopics(String subjectId) =>
      '/curriculum/me/subjects/$subjectId/topics';

  // Course Resources
  static const String courseResources = '/resources/me';
  static String courseResource(String id) => '/resources/$id';

  // Textbooks
  static const String textbooks = '/textbooks';
  static String textbook(String id) => '/textbooks/$id';

  // Learning Materials (teacher resources)
  static const String learningMaterialsMe = '/learning-materials/student/me';
  static String learningMaterial(String id) => '/learning-materials/$id';

  // AI/ML Endpoints
  static const String aiChat = '/ai/chat';
  static String aiChatHistory(String studentId) =>
      '/ai/chat/history/$studentId';
  static const String aiMasteryUpdate = '/ai/mastery/update';
  static String aiMastery(String studentId, String topicId) =>
      '/ai/mastery/$studentId/$topicId';
  static String aiWeakTopics(String studentId, String subjectId) =>
      '/ai/mastery/$studentId/weak/$subjectId';
  static String aiNextQuestion(String studentId, String topicId) =>
      '/ai/content/next-question/$studentId/$topicId';
  static String aiWeeklySummary(String studentId) =>
      '/ai/analytics/student/$studentId/weekly-summary';
  static String aiEngagement(String studentId) =>
      '/ai/analytics/engagement/$studentId';
  static String aiLearningCurve(String studentId, String topicId) =>
      '/ai/analytics/learning-curve/$studentId/$topicId';
  static String aiEvaluate(String studentId) =>
      '/ai/students/$studentId/evaluate';

  // ═══════════════════════════════════════════════════════
  // ─── PARENT-SPECIFIC ENDPOINTS ─────────────────────────
  // ═══════════════════════════════════════════════════════

  // Parent-Children Links
  static const String myChildren = '/parent-students/mychildren';

  // Child Academic Data
  static String childEnrollments(String studentId) =>
      '/enrollments/children/$studentId';
  static String childGoals(String studentId) => '/goals/students/$studentId';
  static const String myGoals = '/goals/me';
  static String goalById(String goalId) => '/goals/$goalId';

  // Enrollments (teacher)
  static const String enrollments = '/enrollments';
  static String classStudents(String classOfferingId) =>
      '/enrollments/class/$classOfferingId/students';
  static const String mySubjects = '/enrollments/mine/subjects';
  static String childSubjects(String studentId) =>
      '/enrollments/children/$studentId/subjects';

  // Grades by Subject
  static String gradesBySubject(String studentId, String subjectId) =>
      '/grade-entries/student/$studentId/by-subject/$subjectId';

  // Grades by Term (released entries grouped by subject)
  static String gradesByTerm(String studentId, String termId) =>
      '/grade-entries/student/$studentId/term/$termId';

  // Grades by Class (teacher)
  static String gradesClass(String classOfferingId) =>
      '/grade-entries/class/$classOfferingId';

  // Grades CRUD (teacher / admin)
  static const String grades = '/grade-entries';
  static const String gradesBulk = '/grade-entries/bulk';
  static const String gradesRelease = '/grade-entries/release';
  static const String gradesGroup = '/grade-entries/group';
  static String gradeById(String id) => '/grade-entries/$id';
  static String gradesStudent(String studentId) =>
      '/grade-entries/student/$studentId';

  // Assignments (teacher)
  static const String assignmentsTeacherMine = '/assignments/teacher/mine';

  // Attendance by Subject
  static String attendanceBySubject(String studentId, String subjectId) =>
      '/reports/attendance/student/$studentId/by-subject/$subjectId';

  // Chat - Parent reads child's history.
  // Backend mounts these under the /chat prefix.
  static String childConversations(String studentId) =>
      '/chat/children/$studentId/conversations';
  static String childConversationMessages(String studentId, String convId) =>
      '/chat/children/$studentId/conversations/$convId/messages';

  // Academic terms (per academic year)
  static String academicYearTerms(String academicYearId) =>
      '/academic-years/$academicYearId/terms';

  // Homeroom
  static const String homeroomMyClass = '/homeroom/my-class';
  static const String homeroomAssign = '/homeroom/assign';
  static const String homeroomAssignments = '/homeroom/assignments';
  static String homeroomAssignment(String id) => '/homeroom/assign/$id';

  // Report Cards
  static const String reportCardsRemarks = '/report-cards/remarks';
  static String reportCardStudentTerm(String studentId, String termId) =>
      '/report-cards/student/$studentId/term/$termId';
  static String reportCardClassTerm(
    String gradeId,
    String sectionId,
    String termId,
  ) => '/report-cards/class/$gradeId/$sectionId/term/$termId';
  static String reportCardStudentYear(
    String studentId,
    String academicYearId,
  ) => '/report-cards/student/$studentId/academic-year/$academicYearId';

  // Parent → Child upcoming
  static String parentChildUpcoming(String studentId) =>
      '/parent-students/children/$studentId/upcoming';

  // Search (global)
  static const String globalSearch = '/search';

  // AI — mastery / content / chat (POST variants)
  static const String aiRecommendationsPost = '/ai/recommendations';
  static const String aiLearningPathPost = '/ai/learning-path';
  static const String aiGenerateLesson = '/ai/content/generate-lesson';
  static const String aiGenerateQuestions = '/ai/content/generate-questions';
  static String aiContentQuestions(String topicId) =>
      '/ai/content/questions/$topicId';
}
