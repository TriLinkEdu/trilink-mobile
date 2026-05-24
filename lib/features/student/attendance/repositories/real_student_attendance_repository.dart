import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/database/app_database.dart';
import '../models/attendance_model.dart';
import 'student_attendance_repository.dart';

class RealStudentAttendanceRepository implements StudentAttendanceRepository {
  final ApiClient _api;
  final StorageService _storage;

  List<AttendanceModel>? _memCache;
  DateTime? _fetchedAt;
  Future<List<AttendanceModel>>? _inFlight;
  String? _cacheStudentId;
  static const Duration _ttl = Duration(hours: 4);

  RealStudentAttendanceRepository({
    ApiClient? apiClient,
    required StorageService storageService,
    // LocalCacheService kept as optional param so DI wiring doesn't break
    dynamic cacheService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService;

  @override
  Future<List<AttendanceModel>> fetchAttendanceRecords() async {
    final studentId = await _resolveStudentId();

    // 1. Return in-memory cache if still fresh
    if (_memCache != null &&
        _fetchedAt != null &&
        _cacheStudentId == studentId &&
        DateTime.now().difference(_fetchedAt!) < _ttl) {
      return _memCache!;
    }

    // 2. Try SQLite
    try {
      final rows = await AppDatabase.instance.getCachedAttendanceRecords(
        studentId,
      );
      if (rows.isNotEmpty) {
        final cachedAt = await AppDatabase.instance.attendanceCachedAt(
          studentId,
        );
        final records = rows.map(_mapFromRow).toList();
        if (cachedAt != null && DateTime.now().difference(cachedAt) < _ttl) {
          _memCache = records;
          _cacheStudentId = studentId;
          _fetchedAt = cachedAt;
          return records;
        }
        // Stale but show while revalidating
        _memCache = records;
        _cacheStudentId = studentId;
      }
    } catch (_) {}

    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchFresh(studentId);
    _inFlight = future;
    try {
      final data = await future;
      _memCache = data;
      _cacheStudentId = studentId;
      _fetchedAt = DateTime.now();
      return data;
    } catch (_) {
      if (_memCache != null) return _memCache!;
      rethrow;
    } finally {
      _inFlight = null;
    }
  }

  Future<List<AttendanceModel>> _fetchFresh(String studentId) async {
    if (studentId.isEmpty) return const [];
    final data = await _api.get(
      ApiConstants.attendanceStudentReport(studentId),
    );
    final records = data['marks'];
    if (records is! List) return const [];

    final mapped =
        records.whereType<Map<String, dynamic>>().map(_mapRecord).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    // Persist to SQLite
    await AppDatabase.instance.upsertAttendanceRecords(
      studentId,
      'student',
      mapped.map((m) => m.toJson()).toList(),
    );

    return mapped;
  }

  AttendanceModel _mapRecord(Map<String, dynamic> raw) {
    final status = _parseStatus((raw['status'] ?? '').toString());
    final markId = (raw['markId'] ?? '').toString();
    final sessionId = (raw['sessionId'] ?? '').toString();
    final classOfferingId = (raw['classOfferingId'] ?? '').toString();

    // Extract subject info from nested object
    final subject = raw['subject'];
    final subjectId = subject is Map<String, dynamic>
        ? (subject['id'] ?? classOfferingId).toString()
        : classOfferingId;
    final subjectName = subject is Map<String, dynamic>
        ? (subject['name'] ?? 'Unknown Subject').toString()
        : 'Unknown Subject';

    // Parse session date from the session object or fall back to top-level date
    final sessionDate = (raw['sessionDate'] ?? raw['date'] ?? '').toString();

    return AttendanceModel(
      id: markId.isNotEmpty ? markId : sessionId,
      subjectId: subjectId,
      subjectName: subjectName,
      date: DateTime.tryParse(sessionDate) ?? DateTime.now(),
      status: status,
    );
  }

  AttendanceStatus _parseStatus(String raw) {
    switch (raw.toLowerCase()) {
      case 'present':
        return AttendanceStatus.present;
      case 'late':
        return AttendanceStatus.late;
      case 'excused':
        return AttendanceStatus.excused;
      default:
        return AttendanceStatus.absent;
    }
  }

  Future<String> _resolveStudentId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  /// Map a SQLite row back to AttendanceModel.
  AttendanceModel _mapFromRow(Map<String, dynamic> row) {
    return AttendanceModel(
      id: (row['id'] ?? '').toString(),
      subjectId: (row['subjectId'] ?? row['subject_id'] ?? '').toString(),
      subjectName:
          (row['subjectName'] ?? row['subject_name'] ?? 'Unknown Subject')
              .toString(),
      date:
          DateTime.tryParse(
            (row['sessionDate'] ?? row['session_date'] ?? row['date'] ?? '')
                .toString(),
          ) ??
          DateTime.now(),
      status: _parseStatus((row['status'] ?? '').toString()),
    );
  }

  @override
  List<AttendanceModel>? getCached() => _memCache;

  @override
  void clearCache() {
    _memCache = null;
    _fetchedAt = null;
    _inFlight = null;
    _cacheStudentId = null;
  }
}
