import '../../../../core/network/api_client.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/course_resource_model.dart';
import 'student_courses_repository.dart';

class RealStudentCoursesRepository implements StudentCoursesRepository {
  final ApiClient _api;

  static const Duration _ttl = Duration(seconds: 30);

  static List<CourseResourceModel>? _resourcesCache;
  static DateTime? _resourcesFetchedAt;
  static Future<List<CourseResourceModel>>? _resourcesInFlight;

  RealStudentCoursesRepository({
    ApiClient? apiClient,
  }) : _api = apiClient ?? ApiClient();

  @override
  Future<List<CourseResourceModel>> fetchCourseResources() async {
    if (_resourcesCache != null && _resourcesFetchedAt != null) {
      final age = DateTime.now().difference(_resourcesFetchedAt!);
      if (age < _ttl) return _resourcesCache!;
    }

    final inFlight = _resourcesInFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchFresh();
    _resourcesInFlight = future;
    try {
      final data = await future;
      _resourcesCache = data;
      _resourcesFetchedAt = DateTime.now();
      return data;
    } finally {
      _resourcesInFlight = null;
    }
  }

  @override
  Future<List<CourseResourceModel>> fetchResourcesBySubject(
    String subjectId,
  ) async {
    final all = await fetchCourseResources();
    final normalized = subjectId.trim().toLowerCase();
    return all
        .where((r) => r.subjectId.trim().toLowerCase() == normalized)
        .toList();
  }

  @override
  Future<CourseResourceModel?> fetchResourceById(String resourceId) async {
    final all = await fetchCourseResources();
    for (final resource in all) {
      if (resource.id == resourceId) return resource;
    }
    return null;
  }

  Future<List<CourseResourceModel>> _fetchFresh() async {
    final rows = await _api.getList(ApiConstants.courseResources);
    return rows
        .whereType<Map<String, dynamic>>()
        .map(CourseResourceModel.fromJson)
        .toList();
  }
}
