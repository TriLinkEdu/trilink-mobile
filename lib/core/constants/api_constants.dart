import 'package:flutter/foundation.dart';

enum ApiEnvironment { local, production }

class ApiConstants {
  ApiConstants._();

  static ApiEnvironment get environment {
    const env = String.fromEnvironment('API_ENV', defaultValue: 'local');
    return env.toLowerCase() == 'production'
        ? ApiEnvironment.production
        : ApiEnvironment.local;
  }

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

  static String get baseUrl {
    const overrideUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );
    if (overrideUrl.isNotEmpty) return overrideUrl;

    return environment == ApiEnvironment.production
        ? productionBaseUrl
        : localBaseUrl;
  }

  static String get wsBaseUrl {
    final base = baseUrl;
    return base.endsWith('/api') ? base.substring(0, base.length - 4) : base;
  }

  static String get fileBaseUrl {
    const overrideUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );
    if (overrideUrl.isNotEmpty) {
      return overrideUrl.endsWith('/api')
          ? overrideUrl.substring(0, overrideUrl.length - 4)
          : overrideUrl;
    }

    if (environment == ApiEnvironment.production) {
      return 'https://trilink-backend-ms68.onrender.com';
    }
    return localBaseUrl.endsWith('/api')
        ? localBaseUrl.substring(0, localBaseUrl.length - 4)
        : localBaseUrl;
  }

  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';
  static const String me = '/auth/me';
  static const String changePassword = '/auth/change-password';

  static const String updateProfile = '/users/me';

  static const String dashboardTeacher = '/dashboard/teacher';
  static const String dashboardParent = '/dashboard/parent';
  static const String dashboardStudent = '/dashboard/student';
  static String childSummary(String studentId) =>
      '/dashboard/children/$studentId/summary';
  static String childDashboard(String studentId) =>
      '/dashboard/children/$studentId';

  static const String activeAcademicYear = '/academic-years/active';

  static const String classOfferingsMine = '/class-offerings/mine';
  static String classOffering(String id) => '/class-offerings/$id';

  static const String attendanceSessions = '/attendance-sessions';
  static String attendanceMarks(String sessionId) =>
      '/attendance-sessions/$sessionId/marks';
  static String attendanceStudentReport(String studentId) =>
      '/reports/attendance/student/$studentId';
  static String attendanceStudentByDay(String studentId, String date) =>
      '/reports/attendance/student/$studentId/by-day?date=$date';
  static String attendanceClassReport(String classOfferingId) =>
      '/reports/attendance/class/$classOfferingId';

  static const String calendarEvents = '/calendar-events';

  static const String announcements = '/announcements';
  static const String announcementsForMe = '/announcements/for-me';

  static const String exams = '/exams';
  static String exam(String id) => '/exams/$id';
  static String examQuestions(String examId) => '/exams/$examId/questions';
  static String examPublish(String examId) => '/exams/$examId/publish';
  static String examAttempts(String examId) => '/exams/$examId/attempts';
  static String examResultsExport(String examId) =>
      '/exams/$examId/results/export';

  static const String questions = '/questions';

  static const String assignmentsMe = '/assignments/me';
  static String assignmentById(String id) => '/assignments/$id';
  static String assignmentSubmission(String id) =>
      '/assignments/$id/submissions';

  static String attemptGrade(String id) => '/attempts/$id/grade';
  static String attemptRelease(String id) => '/attempts/$id/release';
  static String attemptForGrader(String id) => '/attempts/$id/for-grader';
  static String attemptResult(String id) => '/attempts/$id/result';
  static String attemptAnswers(String id) => '/attempts/$id/answers';
  static String attemptSubmit(String id) => '/attempts/$id/submit';

  static const String notifications = '/notifications';
  static String notificationRead(String id) => '/notifications/$id/read';
  static String notificationUnread(String id) => '/notifications/$id/unread';
  static const String notificationsReadAll = '/notifications/read-all';

  static const String chatWsInfo = '/chat/ws-info';
  static const String chatUpload = '/chat/upload';
  static const String conversations = '/conversations';
  static String conversationMembers(String id) => '/conversations/$id/members';
  static const String conversationsInitiate = '/conversations/initiate';
  static String conversation(String id) => '/conversations/$id';
  static String conversationMessages(String id) =>
      '/conversations/$id/messages';
  static String conversationMember(String id, String userId) =>
      '/conversations/$id/members/$userId';
  static String conversationMedia(String id) => '/conversations/$id/media';
  static String messageReactions(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId/reactions';
  static String messageRead(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId/read';
  static String messageEdit(String convId, String msgId) =>
      '/conversations/$convId/messages/$msgId';
  static String messageReadReceipts(String id) => '/messages/$id/read-receipts';
  static const String usersSearch = '/users/search';
  static const String usersPresence = '/users/presence';
  static String blockUser(String id) => '/users/$id/block';
  static const String usersBlocked = '/users/blocked';
  static String chatInteractionProfile(String userId) =>
      '/users/$userId/interaction-profile';

  static const String userSettings = '/me/settings';
  static const String schoolSettings = '/school/settings';
  static const String studentSyncStatus = '/sync/student/status';
  static const String studentSyncTrigger = '/sync/student/trigger';
  static const String integrationsSyncHints = '/integrations/sync-hints';

  static const String filesUpload = '/files/upload';
  static String fileDownload(String id) => '/files/$id/download';

  static const String feedback = '/feedback';
  static const String feedbackMe = '/feedback/me';
  static const String feedbackMine = '/feedback/mine';
  static const String feedbackForTeacher = '/feedback/for-teacher';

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

  static String file(String id) => '/files/$id';
  static String fileAccess(String id) => '/files/$id/access';

  static const String gamificationBadges = '/gamification/badges';
  static const String gamificationMyBadges = '/gamification/me/badges';
  static const String gamificationMyPoints = '/gamification/me/badge-points';
  static const String gamificationMyProgress = '/gamification/me/progress';
  static const String gamificationMyStreak = '/gamification/me/streak';
  static const String gamificationAchievements = '/gamification/achievements';
  static const String gamificationMyAchievements = '/gamification/my-achievements';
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

  static const String myProfile = '/student-profiles/me';
  static String studentProfile(String userId) => '/student-profiles/$userId';
  static String studentDetail(String userId) =>
      '/student-profiles/$userId/detail';

  static String aiRecommendations(String studentId) =>
      '/ai/students/$studentId/recommendations';
  static String aiLearningPath(String studentId) =>
      '/ai/students/$studentId/learning-path';
  static const String aiFeedbackAssistant = '/ai/feedback-assistant';
  static String aiAtRiskStudents(String subjectId) =>
      '/ai/analytics/subject/$subjectId/at-risk';
  static String aiClassPerformance(String subjectId) =>
      '/ai/analytics/subject/$subjectId/class-performance';

  static const String curriculumSubjects = '/curriculum/me/subjects';
  static String curriculumTopics(String subjectId) =>
      '/curriculum/me/subjects/$subjectId/topics';

  static const String courseResources = '/resources/me';
  static String courseResource(String id) => '/resources/$id';

  static const String textbooks = '/textbooks';
  static String textbook(String id) => '/textbooks/$id';

  static const String learningMaterialsMe = '/learning-materials/student/me';
  static String learningMaterial(String id) => '/learning-materials/$id';

  static const String aiChat = '/ai/chat';
  static String aiChatHistory(String studentId) => '/ai/chat/history/$studentId';
  static const String aiMasteryUpdate = '/ai/mastery/update';
  static String aiMastery(String studentId, String topicId) =>
      '/ai/mastery/$studentId/$topicId';
  static String aiWeakTopics(String studentId, String subjectId) =>
      '/ai/mastery/$studentId/weak/$subjectId';
  static String aiNextQuestion(String studentId, String topicId) =>
      '/ai/content/next-question/$studentId/$topicId';
  static String aiWeeklySummary(String studentId) =>
      '/ai/analytics/student/$studentId/weekly-summary';
  static String aiEvaluate(String studentId) => '/ai/students/$studentId/evaluate';

  static const String myChildren = '/parent-students/mychildren';
  static String childEnrollments(String studentId) =>
      '/enrollments/children/$studentId';
  static String childGoals(String studentId) => '/goals/students/$studentId';
  static const String myGoals = '/goals/me';
  static String goalById(String goalId) => '/goals/$goalId';

  static const String enrollments = '/enrollments';
  static String classStudents(String classOfferingId) =>
      '/enrollments/class/$classOfferingId/students';
  static const String mySubjects = '/enrollments/mine/subjects';
  static String childSubjects(String studentId) =>
      '/enrollments/children/$studentId/subjects';

  static String gradesBySubject(String studentId, String subjectId) =>
      '/grades/student/$studentId/by-subject/$subjectId';
  static String gradesClass(String classOfferingId) =>
      '/grades/class/$classOfferingId';

  static String attendanceBySubject(String studentId, String subjectId) =>
      '/reports/attendance/student/$studentId/by-subject/$subjectId';

  static String childConversations(String studentId) =>
      '/chat/children/$studentId/conversations';
  static String childConversationMessages(String studentId, String convId) =>
      '/chat/children/$studentId/conversations/$convId/messages';
}
