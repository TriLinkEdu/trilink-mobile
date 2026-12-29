import '../../../../core/network/api_client.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/models/curriculum_models.dart';
import '../../../../core/database/app_database.dart';
import 'student_curriculum_repository.dart';

class RealStudentCurriculumRepository implements StudentCurriculumRepository {
  final ApiClient _api;

  static const Duration _subjectsTtl = Duration(hours: 24);
  static const Duration _topicsTtl = Duration(hours: 24);

  List<SubjectModel>? _subjectsCache;
  DateTime? _subjectsFetchedAt;
  Future<List<SubjectModel>>? _subjectsInFlight;

  final Map<String, List<TopicModel>> _topicsCache =
      <String, List<TopicModel>>{};
  final Map<String, DateTime> _topicsFetchedAt = <String, DateTime>{};
  final Map<String, Future<List<TopicModel>>> _topicsInFlight =
      <String, Future<List<TopicModel>>>{};

  RealStudentCurriculumRepository({
    ApiClient? apiClient,
    // cacheService kept for DI compatibility — SQLite is used instead
    dynamic cacheService,
  }) : _api = apiClient ?? ApiClient();

  @override
  Future<List<SubjectModel>> fetchSubjects() async {
    await _restoreSubjectsCache();
    if (_subjectsCache != null && _subjectsFetchedAt != null) {
      final age = DateTime.now().difference(_subjectsFetchedAt!);
      if (age < _subjectsTtl) return _subjectsCache!;
    }

    final inFlight = _subjectsInFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchSubjectsFresh();
    _subjectsInFlight = future;
    try {
      final data = await future;
      _subjectsCache = data;
      _subjectsFetchedAt = DateTime.now();
      return data;
    } catch (_) {
      if (_subjectsCache != null) return _subjectsCache!;
      rethrow;
    } finally {
      _subjectsInFlight = null;
    }
  }

  Future<List<SubjectModel>> _fetchSubjectsFresh() async {
    final rows = await _api.getList(ApiConstants.curriculumSubjects);
    final subjects = rows
        .whereType<Map<String, dynamic>>()
        .map(SubjectModel.fromJson)
        .toList();
    // Persist subjects as course_resources with type='subject'
    await AppDatabase.instance.upsertCourseResources(
      subjects.map((s) => {...s.toJson(), 'type': 'subject'}).toList(),
    );
    return subjects;
  }

  @override
  Future<List<TopicModel>> fetchTopics(String subjectId) async {
    await _restoreTopicsCache(subjectId);
    final cached = _topicsCache[subjectId];
    final fetchedAt = _topicsFetchedAt[subjectId];
    if (cached != null && fetchedAt != null) {
      final age = DateTime.now().difference(fetchedAt);
      if (age < _topicsTtl) return cached;
    }

    final inFlight = _topicsInFlight[subjectId];
    if (inFlight != null) return inFlight;

    final future = _fetchTopicsFresh(subjectId);
    _topicsInFlight[subjectId] = future;
    try {
      final data = await future;
      _topicsCache[subjectId] = data;
      _topicsFetchedAt[subjectId] = DateTime.now();
      return data;
    } catch (_) {
      final cachedFallback = _topicsCache[subjectId];
      if (cachedFallback != null) return cachedFallback;
      rethrow;
    } finally {
      _topicsInFlight.remove(subjectId);
    }
  }

  Future<List<TopicModel>> _fetchTopicsFresh(String subjectId) async {
    final rows = await _api.getList(ApiConstants.curriculumTopics(subjectId));
    final topics = rows
        .whereType<Map<String, dynamic>>()
        .map(TopicModel.fromJson)
        .toList();
    // Persist topics as course_resources with type='topic'
    await AppDatabase.instance.upsertCourseResources(
      topics
          .map((t) => {...t.toJson(), 'subjectId': subjectId, 'type': 'topic'})
          .toList(),
    );
    return topics;
  }

  Future<void> _restoreSubjectsCache() async {
    if (_subjectsCache != null) return;
    try {
      final rows = await AppDatabase.instance.getCachedCourseResources();
      final subjects = rows
          .where((r) => r['type'] == 'subject')
          .map((r) => _decodeSubject(r))
          .whereType<SubjectModel>()
          .toList();
      if (subjects.isEmpty) return;
      _subjectsCache = subjects;
      final cachedAt = await AppDatabase.instance.courseResourcesCachedAt();
      _subjectsFetchedAt = cachedAt ?? DateTime.now();
    } catch (_) {}
  }

  Future<void> _restoreTopicsCache(String subjectId) async {
    if (_topicsCache.containsKey(subjectId)) return;
    try {
      final rows = await AppDatabase.instance.getCachedCourseResources(
        subjectId: subjectId,
      );
      final topics = rows
          .where((r) => r['type'] == 'topic')
          .map((r) => _decodeTopic(r))
          .whereType<TopicModel>()
          .toList();
      if (topics.isEmpty) return;
      _topicsCache[subjectId] = topics;
      final cachedAt = await AppDatabase.instance.courseResourcesCachedAt();
      _topicsFetchedAt[subjectId] = cachedAt ?? DateTime.now();
    } catch (_) {}
  }

  SubjectModel? _decodeSubject(Map<String, dynamic> r) {
    try {
      return SubjectModel.fromJson(r);
    } catch (_) {
      return null;
    }
  }

  TopicModel? _decodeTopic(Map<String, dynamic> r) {
    try {
      return TopicModel.fromJson(r);
    } catch (_) {
      return null;
    }
  }

  @override
  List<SubjectModel>? getCached() => _subjectsCache;

  @override
  void clearCache() {
    _subjectsCache = null;
    _subjectsFetchedAt = null;
    _subjectsInFlight = null;
    _topicsCache.clear();
    _topicsFetchedAt.clear();
    _topicsInFlight.clear();
  }
}
