import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:trilink_mobile/core/services/api_service.dart';
import 'package:trilink_mobile/core/services/storage_service.dart';
import 'package:trilink_mobile/core/theme/app_theme.dart';
import 'package:trilink_mobile/core/theme/theme_notifier.dart';
import 'package:trilink_mobile/features/auth/services/auth_service.dart';
import 'package:trilink_mobile/features/parent/announcements/screens/parent_announcements_screen.dart';
import 'package:trilink_mobile/features/parent/attendance/screens/parent_attendance_screen.dart';
import 'package:trilink_mobile/features/parent/chat/screens/parent_chat_screen.dart';
import 'package:trilink_mobile/features/parent/chat/screens/parent_message_view_screen.dart';
import 'package:trilink_mobile/features/parent/dashboard/screens/parent_dashboard_screen.dart';
import 'package:trilink_mobile/features/parent/feedback/screens/parent_feedback_screen.dart';
import 'package:trilink_mobile/features/parent/home/screens/parent_home_screen.dart';
import 'package:trilink_mobile/features/parent/notifications/screens/parent_notifications_screen.dart';
import 'package:trilink_mobile/features/parent/profile_settings/screens/parent_profile_screen.dart';
import 'package:trilink_mobile/features/parent/reports/screens/report_comparison_screen.dart';
import 'package:trilink_mobile/features/parent/reports/screens/weekly_report_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_results_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_student_info_screen.dart';
import 'package:trilink_mobile/features/teacher/announcements/screens/create_announcement_screen.dart';
import 'package:trilink_mobile/features/teacher/announcements/screens/teacher_announcements_screen.dart';
import 'package:trilink_mobile/features/teacher/attendance/screens/attendance_analytics_screen.dart';
import 'package:trilink_mobile/features/teacher/attendance/screens/teacher_attendance_screen.dart';
import 'package:trilink_mobile/features/teacher/calendar/screens/teacher_calendar_screen.dart';
import 'package:trilink_mobile/features/teacher/chat/screens/create_group_screen.dart';
import 'package:trilink_mobile/features/teacher/chat/screens/teacher_chat_conversation_screen.dart';
import 'package:trilink_mobile/features/teacher/chat/screens/teacher_messages_screen.dart';
import 'package:trilink_mobile/features/teacher/classes/screens/class_list_screen.dart';
import 'package:trilink_mobile/features/teacher/dashboard/screens/teacher_dashboard_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/create_exam_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/evaluate_submissions_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/exam_analytics_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/exam_bank_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/live_exam_monitoring_screen.dart';
import 'package:trilink_mobile/features/teacher/exams/screens/teacher_exams_screen.dart';
import 'package:trilink_mobile/features/teacher/notifications/screens/teacher_notifications_screen.dart';
import 'package:trilink_mobile/features/teacher/settings/screens/teacher_settings_screen.dart';
import 'package:trilink_mobile/features/teacher/student_analytics/screens/student_analytics_screen.dart';
import 'package:trilink_mobile/features/teacher/student_analytics/screens/student_list_screen.dart';

/// Mounts every parent and teacher screen against a disposable, seeded backend
/// and fails on render exceptions or error states. See live_api_test.dart.
const _teacher = String.fromEnvironment('LIVE_TEACHER');
const _parent = String.fromEnvironment('LIVE_PARENT');
final _errorText = RegExp(
  r'Exception|is not a subtype|Error:|Cannot |not found',
  caseSensitive: false,
);

/// Real font metrics, so that reported overflows are ones a device would show.
/// Point MATERIAL_FONTS at `<flutter>/bin/cache/artifacts/material_fonts`.
Future<void> _loadRealFonts() async {
  const directory = String.fromEnvironment('MATERIAL_FONTS');
  if (directory.isEmpty) return;
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$directory/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    if (_teacher.isEmpty) return;
    await _loadRealFonts();
    Hive.init(Directory.systemTemp.createTempSync('trilink-screens').path);
    StorageService(await Hive.openBox<dynamic>('screens'));
    ThemeNotifier.instance = ThemeNotifier(StorageService());
  });

  Future<void> signIn(String credentials, String role) async {
    final split = credentials.indexOf(':');
    await AuthService().login(
      email: credentials.substring(0, split),
      password: credentials.substring(split + 1),
      role: role,
    );
  }

  Future<List<String>> mount(
    WidgetTester tester,
    Map<String, Widget> screens,
  ) async {
    final failures = <String>[];
    for (final entry in screens.entries) {
      await tester.runAsync(
        () => tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            // An unlisted family keeps google_fonts from fetching at test time.
            theme: AppTheme.lightThemeWith(fontFamily: 'System'),
            home: entry.value,
          ),
        ),
      );
      // Screens that chain requests start the second one only after a frame.
      for (var round = 0; round < 3; round++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 700)),
        );
        await tester.pump(const Duration(milliseconds: 500));
      }
      Object? error;
      while ((error = tester.takeException()) != null) {
        failures.add('${entry.key}: ${'$error'.split('\n').first}');
      }
      final shown = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .where(_errorText.hasMatch);
      if (shown.isNotEmpty) failures.add('${entry.key}: ${shown.join(' | ')}');
      if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
        failures.add('${entry.key}: still loading');
      }
    }
    await tester.pumpWidget(const SizedBox());
    return failures;
  }

  testWidgets('teacher screens', (tester) async {
    HttpOverrides.global = null;
    tester.view.physicalSize = const Size(1170, 5200);
    tester.view.devicePixelRatio = 3;
    late String examId, studentId, conversationId;
    await tester.runAsync(() async {
      await signIn(_teacher, 'teacher');
      final exams = await ApiService().getExams();
      examId = exams.firstWhere((e) => e['title'] == 'Quiz')['id'] as String;
      final classes = await ApiService().getMyClasses();
      final roster = await ApiService().getClassRoster(
        classes.first['id'] as String,
      );
      studentId = roster.first['studentId'] as String;
      conversationId =
          (await ApiService().getConversations()).first['id'] as String;
    });
    final failures = await mount(tester, {
      'dashboard': const TeacherDashboardScreen(),
      'classes': const ClassListScreen(),
      'students': const StudentListScreen(),
      'student analytics': StudentAnalyticsScreen(
        studentId: studentId,
        studentName: 'Alice',
      ),
      'attendance': const TeacherAttendanceScreen(),
      'attendance analytics': const AttendanceAnalyticsScreen(),
      'exams': const TeacherExamsScreen(),
      'create exam': const CreateExamScreen(),
      'question bank': const ExamBankScreen(),
      'submissions': EvaluateSubmissionsScreen(examId: examId),
      'exam analytics': ExamAnalyticsScreen(examId: examId),
      'live monitoring': LiveExamMonitoringScreen(
        examId: examId,
        examTitle: 'Quiz',
      ),
      'announcements': const TeacherAnnouncementsScreen(),
      'create announcement': const CreateAnnouncementScreen(),
      'calendar': const TeacherCalendarScreen(),
      'messages': const TeacherMessagesScreen(),
      'conversation': TeacherChatConversationScreen(
        threadName: 'Group',
        conversationId: conversationId,
      ),
      'create group': const CreateGroupScreen(),
      'notifications': const TeacherNotificationsScreen(),
      'settings': const TeacherSettingsScreen(),
    });
    expect(failures.join('\n'), isEmpty);
  }, skip: _teacher.isEmpty);

  testWidgets('parent screens', (tester) async {
    HttpOverrides.global = null;
    tester.view.physicalSize = const Size(1170, 5200);
    tester.view.devicePixelRatio = 3;
    late String conversationId;
    await tester.runAsync(() async {
      await signIn(_parent, 'parent');
      final chats = await ApiService().getConversations();
      conversationId = chats.isEmpty ? '' : chats.first['id'] as String;
    });
    final failures = await mount(tester, {
      'home': const ParentHomeScreen(),
      'dashboard': const ParentDashboardScreen(),
      'student info': const ParentStudentInfoScreen(childName: 'alice'),
      'results': const ParentResultsScreen(),
      'attendance': const ParentAttendanceScreen(),
      'comparison': const ReportComparisonScreen(),
      'weekly': const WeeklyReportScreen(childName: 'alice'),
      'announcements': const ParentAnnouncementsScreen(),
      'notifications': const ParentNotificationsScreen(),
      'chat': const ParentChatScreen(),
      if (conversationId.isNotEmpty)
        'message view': ParentMessageViewScreen(conversationId: conversationId),
      'feedback': const ParentFeedbackScreen(),
      'profile': const ParentProfileScreen(),
    });
    expect(failures.join('\n'), isEmpty);
  }, skip: _teacher.isEmpty);
}
