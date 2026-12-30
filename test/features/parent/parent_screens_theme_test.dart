import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:trilink_mobile/core/network/api_client.dart';
import 'package:trilink_mobile/core/services/storage_service.dart';
import 'package:trilink_mobile/core/theme/app_theme.dart';
import 'package:trilink_mobile/core/theme/theme_notifier.dart';
import 'package:trilink_mobile/features/parent/attendance/screens/parent_attendance_by_day_screen.dart';
import 'package:trilink_mobile/features/parent/attendance/screens/parent_attendance_screen.dart';
import 'package:trilink_mobile/features/parent/chat/screens/parent_child_chat_history_screen.dart';
import 'package:trilink_mobile/features/parent/chat/screens/parent_child_conversation_view_screen.dart';
import 'package:trilink_mobile/features/parent/chat/screens/parent_message_view_screen.dart';
import 'package:trilink_mobile/features/parent/feedback/screens/parent_feedback_screen.dart';
import 'package:trilink_mobile/features/parent/reports/screens/weekly_report_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_results_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_student_info_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_subject_detail_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_subject_list_screen.dart';
import 'package:trilink_mobile/features/parent/student_info/screens/parent_teachers_screen.dart';

class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(options, requestStream, cancelFuture) async =>
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );

  @override
  void close({bool force = false}) {}
}

final screens = <String, Widget Function()>{
  'results': () => const ParentResultsScreen(),
  'student info': () => const ParentStudentInfoScreen(childName: 'Child'),
  'subjects': () =>
      const ParentSubjectListScreen(studentId: 'id', childName: 'Child'),
  'subject detail': () => const ParentSubjectDetailScreen(
    studentId: 'id',
    subjectId: 'subject',
    subjectName: 'Mathematics',
  ),
  'teachers': () =>
      const ParentTeachersScreen(studentId: 'id', childName: 'Child'),
  'attendance': () => const ParentAttendanceScreen(childName: 'Child'),
  'attendance by day': () => const ParentAttendanceByDayScreen(
    studentId: 'id',
    date: '2026-01-15',
    childName: 'Child',
  ),
  'message': () => const ParentMessageViewScreen(
    conversationId: 'id',
    teacherName: 'Teacher',
  ),
  'child conversation': () => const ParentChildConversationViewScreen(
    studentId: 'id',
    conversationId: 'id',
    conversationTitle: 'Conversation',
    childName: 'Child',
  ),
  'child chat history': () =>
      const ParentChildChatHistoryScreen(studentId: 'id', childName: 'Child'),
  'feedback': () => const ParentFeedbackScreen(),
  'weekly report': () => const WeeklyReportScreen(childName: 'Child'),
};

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('parent_theme');
    Hive.init(dir.path);
    final storage = StorageService(await Hive.openBox('parent_theme'));
    final client = ApiClient(storageService: storage);
    client.dio.httpClientAdapter = _Offline();
    ThemeNotifier.instance = ThemeNotifier(storage);
    GetIt.instance
      ..registerSingleton<StorageService>(storage)
      ..registerSingleton<ApiClient>(client);
  });

  for (final entry in screens.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('${entry.key} renders in ${brightness.name} mode', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            home: entry.value(),
          ),
        );
        await tester.pump(const Duration(seconds: 1));

        final errors = tester.takeException();
        expect(errors, isNull);
        final background = tester
            .widget<Scaffold>(find.byType(Scaffold).first)
            .backgroundColor;
        if (background != null && background.a > 0) {
          expect(ThemeData.estimateBrightnessForColor(background), brightness);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
  }
}
