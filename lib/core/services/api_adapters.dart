/// Pure translations between backend payloads and the maps the parent and
/// teacher screens render. Values the backend does not provide are left empty;
/// nothing here invents data.
library;

import 'dart:convert';

import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

Json asJson(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Json> asJsonList(dynamic value) =>
    value is List ? value.map(asJson).toList() : <Json>[];

String _fullName(dynamic person) {
  final p = asJson(person);
  return '${p['firstName'] ?? ''} ${p['lastName'] ?? ''}'.trim();
}

DateTime? _parse(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

String formatDateTime(dynamic value) {
  final date = _parse(value);
  return date == null ? '' : DateFormat('MMM d, h:mm a').format(date);
}

String formatDate(dynamic value) {
  final date = _parse(value);
  return date == null ? '' : DateFormat('MMM d, y').format(date);
}

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

int _percent(num part, num whole) =>
    whole == 0 ? 0 : (part / whole * 100).round();

bool _isPresent(dynamic status) => status == 'present' || status == 'late';

String letterGrade(num percent) {
  if (percent >= 90) return 'A';
  if (percent >= 80) return 'B';
  if (percent >= 70) return 'C';
  if (percent >= 60) return 'D';
  return 'F';
}

Json classOffering(Json raw) => {
  ...raw,
  'subject': {'id': raw['subjectId'], 'name': raw['subjectName'] ?? ''},
  'grade': {'id': raw['gradeId'], 'name': raw['gradeName'] ?? ''},
  'section': {'id': raw['sectionId'], 'name': raw['sectionName'] ?? ''},
  'teacher': {'firstName': raw['teacherName'] ?? '', 'lastName': ''},
};

Json announcement(Json raw) {
  final publishAt = _parse(raw['publishAt']);
  final scheduled = publishAt != null && publishAt.isAfter(DateTime.now());
  return {
    ...raw,
    'message': raw['body'] ?? '',
    'status': scheduled ? 'scheduled' : 'sent',
    'audiences': (raw['audience'] ?? '')
        .toString()
        .split(',')
        .map((part) => _capitalize(part.trim()))
        .where((part) => part.isNotEmpty)
        .toList(),
    'createdAt': formatDateTime(raw['publishAt'] ?? raw['createdAt']),
  };
}

Json calendarEvent(Json raw) {
  final time = (raw['time'] ?? '').toString();
  final date = (raw['date'] ?? '').toString();
  return {
    ...raw,
    'startDate': time.isEmpty ? date : '${date}T$time',
    'location': raw['description'] ?? '',
  };
}

Json conversation(Json raw, String currentUserId) {
  final members = asJsonList(raw['members']);
  final others = members.where((m) => m['userId'] != currentUserId).toList();
  final isGroup = raw['type'] == 'group' || raw['type'] == 'class';
  final otherNames = others
      .map((m) => _fullName(m['user']))
      .where((n) => n.isNotEmpty);
  final title = (raw['title'] ?? '').toString();
  final name = isGroup && title.isNotEmpty
      ? title
      : (otherNames.isNotEmpty ? otherNames.join(', ') : title);
  final role = isGroup || others.isEmpty
      ? 'Group'
      : _capitalize((asJson(others.first['user'])['role'] ?? '').toString());
  final unread = (raw['unreadCount'] as num?) ?? 0;
  final last = raw['lastMessageAt'] ?? raw['createdAt'];
  return {
    ...raw,
    'name': name,
    'participantName': name,
    'participantRole': role,
    'subject': role,
    'isGroup': isGroup,
    'participants': members,
    'lastMessage': raw['lastMessageText'] ?? '',
    'lastMessageTime': formatDateTime(last),
    'createdAt': last,
    'read': unread == 0,
  };
}

Json message(Json raw) => {
  ...raw,
  'body': raw['text'] ?? '',
  'content': raw['text'] ?? '',
  'sender': {
    'id': raw['senderId'],
    'firstName': raw['senderName'] ?? '',
    'lastName': '',
  },
};

Json notification(Json raw) => {
  ...raw,
  'read': raw['readAt'] != null,
  'time': formatDateTime(raw['createdAt']),
};

Json exam(Json raw, Map<String, Json> offeringsById) {
  final closes = _parse(raw['closesAt']);
  final published = raw['published'] == true;
  final status = !published
      ? 'draft'
      : (closes != null && closes.isBefore(DateTime.now())
            ? 'completed'
            : 'scheduled');
  final offering = offeringsById[raw['classOfferingId']];
  return {
    ...raw,
    'status': status,
    'subjectName':
        offering?['subjectName'] ?? asJson(raw['classOffering'])['name'] ?? '',
    'date': formatDateTime(raw['opensAt']),
    'studentCount': (raw['attempts'] as List?)?.length ?? 0,
  };
}

/// Submitted attempts only: an unsubmitted attempt cannot be graded.
List<Json> examAttempts(Json raw, num maxPoints) =>
    asJsonList(raw['attempts']).where((a) => a['submittedAt'] != null).map((a) {
      final graded = a['releasedAt'] != null;
      return <String, dynamic>{
        ...a,
        'id': a['attemptId'],
        'status': graded
            ? 'released'
            : (a['needsManualGrading'] == false && a['score'] != null
                  ? 'graded'
                  : 'submitted'),
        'maxScore': maxPoints,
        'student': {'name': _fullName(a), 'studentId': a['studentId']},
        'submittedAt': formatDateTime(a['submittedAt']),
      };
    }).toList();

Json question(Json raw) => {
  ...raw,
  'text': raw['stem'] ?? '',
  'type': switch ((raw['type'] ?? '').toString()) {
    'mcq' => 'MCQ',
    'truefalse' || 'true_false' => 'True/False',
    'fillin' => 'Fill in',
    final other => _capitalize(other),
  },
};

Json classAttendanceReport(Json raw) {
  final sessions = asJsonList(raw['sessions']);
  var total = 0;
  var present = 0;
  var absences = 0;
  var late = 0;
  final weeks = <DateTime, List<int>>{};
  final weekdays = <int, List<int>>{};
  final students = <String, Map<String, dynamic>>{};

  for (final session in sessions) {
    final date = DateTime.tryParse((session['date'] ?? '').toString());
    for (final mark in asJsonList(session['marks'])) {
      final here = _isPresent(mark['status']) ? 1 : 0;
      total += 1;
      present += here;
      if (mark['status'] == 'late') late += 1;
      final student = students.putIfAbsent(
        mark['studentId'].toString(),
        () => {
          'name':
              '${mark['studentFirstName'] ?? ''} ${mark['studentLastName'] ?? ''}'
                  .trim(),
          'absences': 0,
          'totalDays': 0,
        },
      );
      student['totalDays'] = (student['totalDays'] as int) + 1;
      if (here == 0) {
        absences += 1;
        student['absences'] = (student['absences'] as int) + 1;
      }
      if (date != null) {
        final monday = DateTime(
          date.year,
          date.month,
          date.day - date.weekday + 1,
        );
        final week = weeks.putIfAbsent(monday, () => [0, 0]);
        week[0] += here;
        week[1] += 1;
        final day = weekdays.putIfAbsent(date.weekday, () => [0, 0]);
        day[0] += here;
        day[1] += 1;
      }
    }
  }

  final sortedWeeks = weeks.keys.toList()..sort();
  final recentWeeks = sortedWeeks.length > 5
      ? sortedWeeks.sublist(sortedWeeks.length - 5)
      : sortedWeeks;
  final mostAbsent =
      students.values.where((s) => (s['absences'] as int) > 0).toList()..sort(
        (a, b) => (b['absences'] as int).compareTo(a['absences'] as int),
      );

  return {
    'averageAttendance': total == 0 ? 0 : present / total * 100,
    'totalAbsences': absences,
    'lateArrivals': late,
    'weeklyTrends': [
      for (final week in recentWeeks)
        {
          'label': DateFormat('MMM d').format(week),
          'percentage': _percent(weeks[week]![0], weeks[week]![1]),
        },
    ],
    'mostAbsent': mostAbsent.take(5).toList(),
    'dailyBreakdown': [
      for (final day in weekdays.keys.toList()..sort())
        {
          'day': const [
            'Mon',
            'Tue',
            'Wed',
            'Thu',
            'Fri',
            'Sat',
            'Sun',
          ][day - 1],
          'percentage': _percent(weekdays[day]![0], weekdays[day]![1]),
        },
    ],
  };
}

Json childAttendance(Json raw) {
  final marks = asJsonList(raw['marks'])
    ..sort(
      (a, b) =>
          (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()),
    );
  String subjectOf(Json mark) =>
      (asJson(mark['subject'])['name'] ?? '').toString();
  final present = marks.where((m) => _isPresent(m['status'])).length;
  return {
    'records': marks,
    'subjects': marks
        .map(subjectOf)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList(),
    'recentActivity': [
      for (final mark in marks.take(10))
        {
          'status': _capitalize((mark['status'] ?? '').toString()),
          'date': formatDate(mark['date']),
          'subjects': subjectOf(mark),
        },
    ],
    'attendanceRate': marks.isEmpty
        ? '--'
        : '${_percent(present, marks.length)}',
    'totalAbsences': '${marks.where((m) => m['status'] == 'absent').length}',
    'lateArrivals': '${marks.where((m) => m['status'] == 'late').length}',
    'termLabel': 'Attendance Overview',
    'termDates': marks.isEmpty
        ? ''
        : '${formatDate(marks.last['date'])} – ${formatDate(marks.first['date'])}',
  };
}

Json childSummary(Json raw) {
  final attendance = asJson(raw['attendanceSummaryLast30Days']);
  final byStatus = asJson(attendance['byStatus']);
  final average = raw['gradesAveragePercent'] as num?;
  final rate = attendance['attendanceRate'] as num?;
  final absences = (byStatus['absent'] as num?) ?? 0;
  return {
    ...raw,
    'average': average == null ? '--' : '${average.round()}',
    'avgDelta': '',
    'attendance': rate == null ? '--' : '${rate.round()}',
    'absences': '$absences absence${absences == 1 ? '' : 's'}',
    'pendingTasks': '${(raw['upcomingExams'] as List?)?.length ?? 0}',
    'recentActivity': [
      for (final n in asJsonList(raw['recentNotifications']))
        {
          'type': switch ((n['type'] ?? '').toString()) {
            'exam_result' => 'grade',
            final other => other,
          },
          'title': n['title'] ?? '',
          'description': n['body'] ?? '',
          'date': formatDateTime(n['createdAt']),
        },
    ],
  };
}

/// Builds the results screen model from `GET reports/students/:id/report`.
Json childPerformance(Json raw) {
  final student = asJson(raw['student']);
  final period = asJson(raw['period']);
  final average =
      asJson(raw['summary'])['overallSubjectsAveragePercent'] as num?;
  final subjects = <Json>[];
  for (final course in asJsonList(raw['courses'])) {
    final offering = asJson(course['classOffering']);
    final assessments = asJson(course['assessments']);
    final details = asJsonList(assessments['details'])
      ..sort(
        (a, b) => (a['releasedAt'] ?? '').toString().compareTo(
          (b['releasedAt'] ?? '').toString(),
        ),
      );
    final percent = assessments['averagePercent'] as num?;
    subjects.add({
      'name': asJson(offering['subject'])['name'] ?? '',
      'teacher': _fullName(offering['teacher']),
      'grade': percent == null ? '--' : '${percent.round()}%',
      'gradeLabel': percent == null ? '' : letterGrade(percent),
      'details': [
        for (final d in details)
          {
            'name': d['title'] ?? '',
            'grade': '${(d['percent'] as num? ?? 0).round()}%',
          },
      ],
      'trend': details.length < 2
          ? null
          : [for (final d in details) (d['percent'] as num? ?? 0).toDouble()],
    });
  }
  return {
    'grade': [
      student['grade'],
      student['section'],
    ].where((part) => part != null && part.toString().isNotEmpty).join(' – '),
    'semester':
        '${formatDate(period['startDate'])} – ${formatDate(period['endDate'])}',
    'termAverage': average == null ? '--' : average.round(),
    'gpa': '',
    'classRank': '',
    'subjects': subjects,
  };
}

Json comparison(Json previous, Json current) {
  num? overall(Json report) =>
      asJson(report['summary'])['overallSubjectsAveragePercent'] as num?;
  Map<String, num> bySubject(Json report) => {
    for (final course in asJsonList(report['courses']))
      if (asJson(course['assessments'])['averagePercent'] != null)
        (asJson(asJson(course['classOffering'])['subject'])['name'] ?? '')
                .toString():
            asJson(course['assessments'])['averagePercent'] as num,
  };
  String signed(num value) => '${value > 0 ? '+' : ''}${value.round()}';

  final before = bySubject(previous);
  final after = bySubject(current);
  final was = overall(previous);
  final now = overall(current);
  return {
    'previousPeriod': {
      'label': 'Previous 90 days',
      'average': was?.round() ?? '--',
    },
    'currentPeriod': {'label': 'Last 90 days', 'average': now?.round() ?? '--'},
    if (was != null && now != null) 'change': signed(now - was),
    'subjects': [
      for (final name in {...before.keys, ...after.keys})
        {
          'name': name,
          'previous': before[name]?.round() ?? '--',
          'current': after[name]?.round() ?? '--',
          'change': before[name] != null && after[name] != null
              ? signed(after[name]! - before[name]!)
              : '',
        },
    ],
  };
}

Json weeklySummary(Json raw) {
  final children = asJsonList(raw['children']);
  final highlights = <String>[];
  final subjects = <Json>[];
  final percents = <num>[];
  final rates = <num>[];
  for (final child in children) {
    final name = (child['name'] ?? '').toString();
    final rate =
        asJson(child['attendanceThisWeek'])['presentOrLateRate'] as num?;
    if (rate != null) {
      rates.add(rate);
      highlights.add(
        '$name attended ${(rate * 100).round()}% of recorded classes',
      );
    }
    for (final a in asJsonList(child['assessments'])) {
      final percent = a['percent'] as num? ?? 0;
      percents.add(percent);
      highlights.add('$name scored ${percent.round()}% on ${a['title']}');
      subjects.add({
        'name': children.length > 1 ? '$name · ${a['title']}' : a['title'],
        'grade': '${percent.round()}%',
      });
    }
  }
  num mean(List<num> values) => values.reduce((a, b) => a + b) / values.length;
  return {
    'weekLabel':
        '${formatDate(raw['weekFrom'])} – ${formatDate(raw['weekThrough'])}',
    'overallGrade': percents.isEmpty ? '--' : '${mean(percents).round()}%',
    'summary': highlights.isEmpty
        ? 'No attendance or results have been recorded this week.'
        : '${percents.length} result${percents.length == 1 ? '' : 's'} published this week.',
    'highlights': highlights,
    'subjects': subjects,
    if (rates.isNotEmpty) 'attendanceRate': '${(mean(rates) * 100).round()}',
  };
}

Json studentPerformance(Json raw) {
  final recent = asJsonList(
    asJson(raw['examsReleased'])['recent'],
  ).reversed.toList();
  final trends = [
    for (final r in recent)
      _percent((r['score'] as num?) ?? 0, (r['maxPoints'] as num?) ?? 100),
  ];
  final attendance = asJson(raw['attendanceAllTime']);
  final rate = attendance['presentOrLateRate'] as num?;
  return {
    'gpa': null,
    'absences': asJson(attendance['byStatus'])['absent'] ?? 0,
    'attendancePercent': rate == null ? 0 : rate * 100,
    'gradeTrends': trends,
    'trendLabels': [for (final r in recent) (r['title'] ?? '').toString()],
    'trendChange': trends.length < 2 ? 0 : trends.last - trends.first,
    'grade': asJson(raw['student'])['grade'] ?? '',
  };
}

/// Settings are stored as one JSON string on the server.
Json decodeSettings(Json raw) {
  try {
    return asJson(jsonDecode((raw['settingsJson'] ?? '{}').toString()));
  } on FormatException {
    return <String, dynamic>{};
  }
}
