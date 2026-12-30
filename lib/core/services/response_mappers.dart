Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? value) =>
    value is List ? value.whereType<Map>().map(_map).toList() : [];

List<Map<String, dynamic>> atRiskFromAnalytics(Map<String, dynamic> data) {
  return [..._maps(data['high_risk']), ..._maps(data['medium_risk'])].map((s) {
    final mastery = (s['avg_mastery'] as num?)?.toDouble() ?? 0;
    final assessed = (s['topics_assessed'] as num?)?.toInt() ?? 0;
    final critical = (s['critical_topics'] as num?)?.toInt() ?? 0;
    return <String, dynamic>{
      'studentId': s['student_id'],
      'firstName': s['name'] ?? 'Unknown',
      'lastName': '',
      'riskScore': (1 - mastery).clamp(0.0, 1.0),
      'riskLevel': (s['risk_level'] as String? ?? '').toLowerCase(),
      'reason': assessed == 0
          ? 'No quiz activity yet'
          : 'Average mastery ${(mastery * 100).round()}%, $critical critical topic(s)',
    };
  }).toList();
}

List<Map<String, dynamic>> topicsFromClassPerformance(
  Map<String, dynamic> data,
) {
  return _maps(data['all_topics'])
      .where((t) => t['avg_mastery'] is num)
      .map(
        (t) => <String, dynamic>{
          'topicName': t['topic_name'],
          'averageMastery': t['avg_mastery'],
        },
      )
      .toList();
}

class ReleasedExam {
  final String title;
  final double percent;
  const ReleasedExam(this.title, this.percent);
}

class StudentPerformanceSummary {
  final String classLabel;
  final int absences;
  final double? attendanceRate;
  final List<ReleasedExam> exams;

  const StudentPerformanceSummary({
    required this.classLabel,
    required this.absences,
    required this.attendanceRate,
    required this.exams,
  });

  double? get examAverage => exams.isEmpty
      ? null
      : exams.fold<double>(0, (sum, e) => sum + e.percent) / exams.length;

  factory StudentPerformanceSummary.fromJson(Map<String, dynamic> json) {
    final student = _map(json['student']);
    final attendance = _map(json['attendanceAllTime']);
    final exams = <ReleasedExam>[];
    for (final e in _maps(_map(json['examsReleased'])['recent'])) {
      final score = e['score'] as num?;
      final max = e['maxPoints'] as num?;
      if (score == null || max == null || max <= 0) continue;
      exams.add(
        ReleasedExam(e['title'] as String? ?? 'Exam', score / max * 100),
      );
    }
    return StudentPerformanceSummary(
      classLabel: [
        student['grade'],
        student['section'],
      ].whereType<String>().where((v) => v.isNotEmpty).join(' '),
      absences: (_map(attendance['byStatus'])['absent'] as num?)?.toInt() ?? 0,
      attendanceRate: (attendance['presentOrLateRate'] as num?)?.toDouble(),
      exams: exams,
    );
  }
}

class PeriodSummary {
  final double? attendanceRate;
  final double? examAverage;
  final int attendanceMarks;
  final int releasedExams;

  const PeriodSummary({
    this.attendanceRate,
    this.examAverage,
    this.attendanceMarks = 0,
    this.releasedExams = 0,
  });

  bool get isEmpty => attendanceMarks == 0 && releasedExams == 0;

  factory PeriodSummary.fromJson(Object? json) {
    final attendance = _map(_map(json)['attendance']);
    final exams = _map(_map(json)['exams']);
    return PeriodSummary(
      attendanceRate: (attendance['presentOrLateRate'] as num?)?.toDouble(),
      examAverage: (exams['averageScore'] as num?)?.toDouble(),
      attendanceMarks: (attendance['totalMarks'] as num?)?.toInt() ?? 0,
      releasedExams: (exams['releasedAttempts'] as num?)?.toInt() ?? 0,
    );
  }
}
