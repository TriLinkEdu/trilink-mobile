import 'package:flutter_test/flutter_test.dart';
import 'package:trilink_mobile/core/services/response_mappers.dart';

void main() {
  test('at-risk groups become one list, high risk first', () {
    final rows = atRiskFromAnalytics({
      'high_risk': [
        {
          'student_id': 'a',
          'name': 'Alice',
          'avg_mastery': 0.2,
          'topics_assessed': 3,
          'critical_topics': 2,
          'risk_level': 'HIGH',
        },
      ],
      'medium_risk': [
        {'student_id': 'b', 'name': 'Bob', 'topics_assessed': 0},
      ],
    });
    expect(rows.map((r) => r['studentId']), ['a', 'b']);
    expect(rows.first['riskLevel'], 'high');
    expect(rows.first['reason'], 'Average mastery 20%, 2 critical topic(s)');
    expect(rows.last['reason'], 'No quiz activity yet');
  });

  test('class topics without any assessment are left out', () {
    final topics = topicsFromClassPerformance({
      'all_topics': [
        {'topic_name': 'Cells', 'avg_mastery': 0.4},
        {'topic_name': 'Genes', 'avg_mastery': null},
      ],
    });
    expect(topics, [
      {'topicName': 'Cells', 'averageMastery': 0.4},
    ]);
  });

  test('performance reads attendance and released exams', () {
    final summary = StudentPerformanceSummary.fromJson({
      'student': {'grade': 'Grade 9', 'section': 'A'},
      'attendanceAllTime': {
        'byStatus': {'present': 3, 'absent': 1},
        'presentOrLateRate': 0.75,
      },
      'examsReleased': {
        'recent': [
          {'title': 'Quiz', 'score': 8, 'maxPoints': 10},
          {'title': 'Unmarked', 'score': null, 'maxPoints': 10},
        ],
      },
    });
    expect(summary.classLabel, 'Grade 9 A');
    expect(summary.absences, 1);
    expect(summary.attendanceRate, 0.75);
    expect(summary.examAverage, 80);
  });

  test('an empty period is reported as empty', () {
    final period = PeriodSummary.fromJson({
      'attendance': {'totalMarks': 0, 'presentOrLateRate': null},
      'exams': {'releasedAttempts': 0, 'averageScore': null},
    });
    expect(period.isEmpty, isTrue);
    expect(period.attendanceRate, isNull);
  });
}
