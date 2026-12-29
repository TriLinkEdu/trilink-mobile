import '../../../core/services/api_service.dart';

String classLabel(Map<String, dynamic> offering) =>
    (offering['displayName'] ?? offering['subjectName'] ?? 'Class').toString();

/// One entry per subject the teacher teaches, keyed by subject id.
Future<Map<String, String>> loadTeachingSubjects() async => {
  for (final offering in await ApiService().getMyClasses())
    offering['subjectId'] as String: offering['subjectName'] as String? ?? '',
};

/// Students across all of the teacher's classes, each listed once.
Future<List<Map<String, dynamic>>> loadMyStudents() async {
  final classes = await ApiService().getMyClasses();
  final rosters = await Future.wait([
    for (final offering in classes)
      ApiService().getClassRoster(offering['id'] as String),
  ]);
  final students = <String, Map<String, dynamic>>{};
  for (var i = 0; i < classes.length; i++) {
    for (final student in rosters[i]) {
      students.putIfAbsent(student['studentId'] as String, () {
        return {
          ...student,
          'name': '${student['firstName'] ?? ''} ${student['lastName'] ?? ''}'
              .trim(),
          'className': classLabel(classes[i]),
        };
      });
    }
  }
  return students.values.toList()
    ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
}
