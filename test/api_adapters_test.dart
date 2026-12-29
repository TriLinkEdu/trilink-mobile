import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trilink_mobile/core/services/api_adapters.dart';

/// `fixtures/api_responses.json` holds payloads captured from a running backend.
void main() {
  final fixtures = asJson(
    jsonDecode(File('test/fixtures/api_responses.json').readAsStringSync()),
  );
  Json object(String key) => asJson(fixtures[key]);
  List<Json> list(String key) => asJsonList(fixtures[key]);

  test('class offerings expose nested subject, grade and section', () {
    final offering = classOffering(list('offerings').single);
    expect(offering['subject']['name'], 'Biology');
    expect(offering['grade']['name'], 'Grade 9');
    expect(offering['section']['name'], 'A');
  });

  test('class attendance totals are derived from the recorded marks', () {
    final report = classAttendanceReport(object('classAttendance'));
    expect(report['averageAttendance'], 50);
    expect(report['totalAbsences'], 1);
    expect(report['mostAbsent'].single['name'], 'bob User');
    expect(report['weeklyTrends'].single['percentage'], 50);
    expect(report['dailyBreakdown'].single['percentage'], 50);
  });

  test("a child's attendance, summary and results come from real records", () {
    final attendance = childAttendance(object('childAttendance'));
    expect(attendance['attendanceRate'], '100');
    expect(attendance['subjects'], ['Biology']);

    final summary = childSummary(object('childSummary'));
    expect(summary['average'], '8');
    expect(summary['absences'], '0 absences');

    final results = childPerformance(object('childReport'));
    final subject = (results['subjects'] as List).single;
    expect(subject['name'], 'Biology');
    expect(subject['teacher'], 'teacher User');
    expect(subject['grade'], '8%');
    expect(subject['trend'], isNull);
    expect(results['gpa'], '');
  });

  test('period comparison and weekly summary', () {
    final compared = comparison(const {}, object('childReport'));
    expect(compared['previousPeriod']['average'], '--');
    expect(compared['currentPeriod']['average'], 8);
    expect(compared.containsKey('change'), isFalse);

    final week = weeklySummary(object('weekly'));
    expect(week['overallGrade'], '8%');
    expect(week['highlights'], contains('alice User scored 8% on Quiz'));
    expect(weeklySummary(const {})['overallGrade'], '--');
  });

  test('exam, attempts and questions', () {
    final offerings = {
      for (final o in list('offerings')) o['id'] as String: o,
    };
    expect(exam(list('exams').single, offerings)['subjectName'], 'Biology');
    final attempt = examAttempts(object('examAttempts'), 100).single;
    expect(attempt['status'], 'released');
    expect(attempt['student']['name'], 'alice User');
    expect(question(list('questions').single)['text'], 'Cell powerhouse?');
  });

  test('conversations and messages', () {
    final raw = list('conversations').single;
    final chat = conversation(raw, 'nobody');
    expect(chat['name'], 'Group');
    expect(chat['isGroup'], isTrue);
    expect(chat['lastMessage'], 'hi');

    final messages = asJsonList(object('messages')['messages']).map(message);
    expect(messages.single['content'], 'hi');
    expect(messages.single['sender']['firstName'], 'teacher User');
  });

  test('announcements, calendar, notifications and settings', () {
    expect(announcement(list('announcements').single)['message'], 'Body text');
    expect(calendarEvent(list('calendar').single)['startDate'], endsWith('T10:00'));
    expect(notification(list('notifications').first)['read'], isFalse);
    expect(decodeSettings({'settingsJson': '{"a":true}'}), {'a': true});
    expect(decodeSettings({'settingsJson': 'not json'}), isEmpty);
  });
}
