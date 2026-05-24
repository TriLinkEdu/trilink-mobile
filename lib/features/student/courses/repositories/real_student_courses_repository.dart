import '../../../../core/network/api_client.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/database/app_database.dart';
import '../models/course_resource_model.dart';
import 'student_courses_repository.dart';

class RealStudentCoursesRepository implements StudentCoursesRepository {
  final ApiClient _api;

  static const Duration _ttl = Duration(hours: 24);

  List<CourseResourceModel>? _resourcesCache;
  DateTime? _resourcesFetchedAt;
  Future<List<CourseResourceModel>>? _resourcesInFlight;

  RealStudentCoursesRepository({
    ApiClient? apiClient,
    // cacheService kept for DI compatibility — SQLite is used instead
    dynamic cacheService,
  }) : _api = apiClient ?? ApiClient();

  @override
  Future<List<CourseResourceModel>> fetchCourseResources() async {
    await _restoreCache();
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
    } catch (_) {
      if (_resourcesCache != null) return _resourcesCache!;
      rethrow;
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
    final resources = rows
        .whereType<Map<String, dynamic>>()
        .map((json) => CourseResourceModel.fromJson(json))
        .toList();
    // Persist to SQLite
    await AppDatabase.instance.upsertCourseResources(
      resources.map((r) => r.toJson()).toList(),
    );
    return resources;
  }

  Future<void> _restoreCache() async {
    if (_resourcesCache != null) return;
    try {
      final cachedAt = await AppDatabase.instance.courseResourcesCachedAt();
      if (cachedAt == null) return;
      final rows = await AppDatabase.instance.getCachedCourseResources();
      if (rows.isEmpty) return;
      _resourcesCache = rows
          .map((json) => CourseResourceModel.fromJson(json))
          .toList();
      _resourcesFetchedAt = cachedAt;
    } catch (_) {}
  }

  @override
  List<CourseResourceModel>? getCached() => _resourcesCache;

  @override
  void clearCache() {
    _resourcesCache = null;
    _resourcesFetchedAt = null;
    _resourcesInFlight = null;
  }
}
