import '../models/student_growth_models.dart';

abstract class StudentAnalyticsRepository {
  /// Sync cache getters — return last successful result or null on cold start.
  StudentWeeklySnapshot? getCachedSnapshot();
  StudentPerformanceTrends? getCachedTrends();
  StudentAttendanceInsight? getCachedInsight();
  List<StudentActionItem>? getCachedActionPlan();

  Future<StudentWeeklySnapshot> fetchWeeklySnapshot();

  Future<StudentPerformanceTrends> fetchPerformanceTrends();

  Future<StudentAttendanceInsight> fetchAttendanceInsight();

  Future<List<StudentActionItem>> fetchActionPlan();

  void clearCache() {}
}
