import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/local_cache_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../shared/repositories/student_progress_repository.dart';
import '../models/dashboard_data_model.dart';
import 'student_dashboard_repository.dart';

class RealStudentDashboardRepository implements StudentDashboardRepository {
  final ApiClient _api;
  final StudentProgressRepository _progressRepository;
  final StorageService _storage;
  final LocalCacheService _cacheService;

  DashboardDataModel? _cache;
  DateTime? _fetchedAt;
  Future<DashboardDataModel>? _inFlight;
  // No TTL - rely on persistent cache + network fetch

  RealStudentDashboardRepository({
    ApiClient? apiClient,
    required StudentProgressRepository progressRepository,
    required StorageService storageService,
    required LocalCacheService cacheService,
  }) : _api = apiClient ?? ApiClient(),
       _progressRepository = progressRepository,
       _storage = storageService,
       _cacheService = cacheService;

  @override
  Future<DashboardDataModel> fetchDashboardData() async {
    final userId = await _currentUserId();
    _restoreCache(userId);
    if (_cache != null && _fetchedAt != null) {
      final age = DateTime.now().difference(_fetchedAt!);
      // Return in-memory cache if available (no TTL check)
    }

    if (_inFlight != null) return _inFlight!;

    final future = _fetchFresh();
    _inFlight = future;
    try {
      final data = await future;
      _cache = data;
      _fetchedAt = DateTime.now();
      await _cacheService.write(_cacheKey(userId), data.toJson());
      return data;
    } catch (_) {
      if (_cache != null) return _cache!;
      rethrow;
    } finally {
      _inFlight = null;
    }
  }

  Future<DashboardDataModel> _fetchFresh() async {
    final json = await _api.get(ApiConstants.dashboardStudent);
    final progress = await _progressRepository.fetchProgress();

    final attendance = _readDouble(
      (json['attendanceSummaryLast30Days']
          as Map<String, dynamic>?)?['presentOrLateRate'],
      fallback: 0,
    );

    final upcoming = _readList(json['upcomingExams']);
    final nextUp = upcoming.isEmpty ? null : _toNextUp(upcoming.first);

    final announcementsData = _readList(json['recentAnnouncements']);
    final recentAnnouncements = announcementsData
        .map(_toAnnouncement)
        .whereType<DashboardAnnouncementSnippet>()
        .toList();

    final user = await _storage.getUser();
    final levelTitle = _resolveLevelTitle(user);

    return DashboardDataModel(
      stats: DashboardStatsModel(
        streakDays: progress.currentStreak,
        totalXp: progress.totalXp,
        level: progress.level,
        levelTitle: levelTitle,
        attendancePercent: attendance,
      ),
      nextUp: nextUp,
      recentAnnouncements: recentAnnouncements,
      recentGradeHighlight: null,
    );
  }

  NextUpItemModel _toNextUp(Map<String, dynamic> raw) {
    final classOfferingId = (raw['classOfferingId'] ?? '').toString();
    return NextUpItemModel(
      id: (raw['id'] ?? '').toString(),
      title: (raw['title'] ?? 'Upcoming exam').toString(),
      subtitle: 'Prepare before the exam window closes',
      type: 'exam',
      subjectId: classOfferingId,
      subjectName: 'Class',
      dueAt: _nextUpDate(raw),
      participantCount: 0,
    );
  }

  DateTime _nextUpDate(Map<String, dynamic> raw) {
    final now = DateTime.now();
    final opensAt = DateTime.tryParse((raw['opensAt'] ?? '').toString());
    if (opensAt != null && opensAt.isAfter(now)) return opensAt;
    return DateTime.tryParse((raw['closesAt'] ?? '').toString()) ?? now;
  }

  DashboardAnnouncementSnippet? _toAnnouncement(Map<String, dynamic> raw) {
    final createdAt = DateTime.tryParse((raw['createdAt'] ?? '').toString());
    if (createdAt == null) return null;
    return DashboardAnnouncementSnippet(
      id: (raw['id'] ?? '').toString(),
      title: (raw['title'] ?? 'Notification').toString(),
      authorName: (raw['authorName'] ?? 'School').toString(),
      snippet: (raw['body'] ?? '').toString(),
      createdAt: createdAt,
    );
  }

  List<Map<String, dynamic>> _readList(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<Map<String, dynamic>>().toList();
  }

  double _readDouble(dynamic value, {required double fallback}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  String _resolveLevelTitle(Map<String, dynamic>? user) {
    final grade = (user?['grade'] ?? '').toString().trim();
    if (grade.isNotEmpty) return grade;
    return 'Student';
  }

  Future<String> _currentUserId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  String _cacheKey(String userId) =>
      userId.isEmpty ? 'student_dashboard_v1' : 'student_dashboard_v1_$userId';

  @override
  DashboardDataModel? getCached() => _cache;

  @override
  void clearCache() {
    _cache = null;
    _fetchedAt = null;
    _inFlight = null;
  }

  void _restoreCache(String userId) {
    if (_cache != null) return;
    final entry = _cacheService.read(_cacheKey(userId));
    if (entry == null || entry.data is! Map<String, dynamic>) return;
    _cache = DashboardDataModel.fromJson(
      Map<String, dynamic>.from(entry.data as Map),
    );
    _fetchedAt = entry.savedAt;
  }
}
