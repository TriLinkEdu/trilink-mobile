import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:trilink_mobile/core/network/api_client.dart';
import 'package:trilink_mobile/core/services/api_service.dart';
import 'package:trilink_mobile/core/services/storage_service.dart';

/// Drives every parent and teacher request against a disposable, seeded backend.
/// It creates records, so never point it at real data. Skipped unless run with:
///   flutter test test/live_api_test.dart
///     --dart-define=API_BASE_URL=http://127.0.0.1:PORT/api
///     --dart-define=LIVE_TEACHER=email:password
///     --dart-define=LIVE_PARENT=email:password
const _teacher = String.fromEnvironment('LIVE_TEACHER');
const _parent = String.fromEnvironment('LIVE_PARENT');

void main() {
  late final api = ApiService();

  Future<void> signIn(String credentials) async {
    final split = credentials.indexOf(':');
    final data = await ApiClient().post(
      '/auth/login',
      data: {
        'email': credentials.substring(0, split),
        'password': credentials.substring(split + 1),
      },
    );
    await StorageService().saveTokens(
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
    );
    await StorageService().saveUser(data['user'] as Map<String, dynamic>);
  }

  setUpAll(() async {
    if (_teacher.isEmpty) return;
    Hive.init(Directory.systemTemp.createTempSync('trilink-live').path);
    StorageService(await Hive.openBox<dynamic>('live'));
  });

  test('teacher requests', () async {
    await signIn(_teacher);
    final today = DateTime.now().toIso8601String().substring(0, 10);

    await api.getTeacherDashboard();
    final offering = (await api.getMyClasses()).first;
    final classId = offering['id'] as String;
    final roster = await api.getClassRoster(classId);
    final studentIds = [for (final s in roster) s['studentId'] as String];
    expect(studentIds, isNotEmpty);

    await api.submitAttendance(classId, today, {
      for (final id in studentIds) id: 'late',
    });
    final marked = await api.getAttendanceRoster(classId, today);
    expect(marked.map((s) => s['status']).toSet(), {'late'});
    await api.getClassAttendanceReport(classId);

    final questionId = await api.createQuestion(
      type: 'mcq',
      stem: 'Live question',
      subjectId: offering['subjectId'] as String,
      options: ['a', 'b', 'c', 'd'],
      answerKey: 'b',
    );
    await api.createExam(
      title: 'Live exam',
      classOfferingId: classId,
      opensAt: DateTime.now(),
      durationMinutes: 20,
      questions: [(questionId: questionId, points: 5)],
      publish: true,
    );
    final exams = await api.getExams();
    final live = exams.firstWhere((e) => e['title'] == 'Live exam');
    expect(live['status'], 'scheduled');
    expect((await api.getExamRoster(live['id'] as String)), isNotEmpty);
    expect(await api.getExamAttempts(live['id'] as String), isEmpty);
    final graded = exams.firstWhere((e) => e['title'] == 'Quiz');
    final attempt = (await api.getExamAttempts(graded['id'] as String)).first;
    await api.gradeAttempt(attempt['id'] as String, 9);
    await api.releaseAttempt(attempt['id'] as String);
    expect(await api.getQuestions(), isNotEmpty);

    await api.createAnnouncement(
      title: 'Live notice',
      body: 'Hello class',
      audience: 'class',
      classOfferingId: classId,
    );
    expect(await api.getAnnouncements(), isNotEmpty);
    await api.createCalendarEvent(
      title: 'Live event',
      type: 'Lecture',
      start: DateTime.now().add(const Duration(days: 1)),
      description: 'Room 2',
    );
    expect(await api.getCalendarEvents(), isNotEmpty);

    await api.createGroupConversation(title: 'Live group', memberIds: studentIds);
    final group = (await api.getConversations())
        .firstWhere((c) => c['name'] == 'Live group');
    await api.sendMessage(group['id'] as String, 'Welcome');
    final messages = await api.getMessages(group['id'] as String);
    expect(messages.last['content'], 'Welcome');

    await api.updateUserSettings({'predictiveInsights': false});
    expect((await api.getUserSettings())['predictiveInsights'], isFalse);
    await api.updateProfile({'phone': '+251911000000'});

    await api.getStudentPerformance(studentIds.first);
    await api.getStudentProfile(studentIds.first);
    final notifications = await api.getNotifications();
    if (notifications.isNotEmpty) {
      await api.markNotificationRead(notifications.first['id'] as String);
    }
    await api.markAllNotificationsRead();
  }, skip: _teacher.isEmpty);

  test('parent requests', () async {
    await signIn(_parent);
    final child = (await api.getMyChildren()).first;
    final studentId = child['studentId'] as String;
    expect((child['student'] as Map)['grade'], isNotNull);

    await api.getChildSummary(studentId);
    expect(await api.getChildEnrollments(studentId), isNotEmpty);
    expect((await api.getStudentAttendanceReport(studentId))['records'], isNotEmpty);
    expect((await api.getChildPerformanceReport(studentId))['subjects'], isNotEmpty);
    await api.getStudentCompare(studentId);
    await api.getParentWeeklySummary();
    expect(await api.getAnnouncementsForMe(), isNotEmpty);
    await api.getConversations();
    await api.getNotifications();
    await api.submitFeedback(category: 'general', message: 'Live feedback');

    final password = _parent.substring(_parent.indexOf(':') + 1);
    await api.changePassword(password, '$password-changed');
    await api.changePassword('$password-changed', password);
    await api.getMyChildren();
  }, skip: _teacher.isEmpty);
}
