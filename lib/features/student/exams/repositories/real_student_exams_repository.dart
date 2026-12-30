import 'dart:convert';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/local_cache_service.dart';
import '../../../../core/services/storage_service.dart';
import '../models/exam_model.dart';
import 'student_exams_repository.dart';

class RealStudentExamsRepository implements StudentExamsRepository {
  final ApiClient _api;
  final StorageService _storage;
  final LocalCacheService _cacheService;

  static const Duration _listTtl = Duration(minutes: 30);
  static const Duration _examTtl = Duration(hours: 1);

  List<ExamModel>? _listCache;
  DateTime? _listFetchedAt;
  Future<List<ExamModel>>? _listInFlight;

  final Map<String, ExamModel> _examCache = <String, ExamModel>{};
  final Map<String, DateTime> _examFetchedAt = <String, DateTime>{};
  final Map<String, Future<ExamModel>> _examInFlight =
      <String, Future<ExamModel>>{};

  RealStudentExamsRepository({
    ApiClient? apiClient,
    required StorageService storageService,
    required LocalCacheService cacheService,
  }) : _api = apiClient ?? ApiClient(),
       _storage = storageService,
       _cacheService = cacheService;

  @override
  Future<List<ExamModel>> fetchAvailableExams() async {
    final userId = await _currentUserId();
    _restoreListCache(userId);
    if (_listCache != null && _listFetchedAt != null) {
      final age = DateTime.now().difference(_listFetchedAt!);
      if (age < _listTtl) return _listCache!;
    }

    final inFlight = _listInFlight;
    if (inFlight != null) return inFlight;

    final future = _fetchAvailableExamsFresh();
    _listInFlight = future;
    try {
      final data = await future;
      _listCache = data;
      _listFetchedAt = DateTime.now();
      await _cacheService.write(
        _listCacheKey(userId),
        data.map((item) => item.toJson()).toList(),
      );
      return data;
    } catch (_) {
      if (_listCache != null) return _listCache!;
      rethrow;
    } finally {
      _listInFlight = null;
    }
  }

  Future<List<ExamModel>> _fetchAvailableExamsFresh() async {
    final rows = await _api.getList(ApiConstants.exams);
    final out = <ExamModel>[];
    for (final raw in rows.whereType<Map<String, dynamic>>()) {
      out.add(_mapExamSummary(raw));
    }
    return out;
  }

  @override
  Future<ExamModel> fetchExamQuestions(String examId) async {
    final userId = await _currentUserId();
    _restoreExamCache(userId, examId);
    final cached = _examCache[examId];
    final fetchedAt = _examFetchedAt[examId];
    if (cached != null && fetchedAt != null) {
      final age = DateTime.now().difference(fetchedAt);
      if (age < _examTtl) return cached;
    }

    final inFlight = _examInFlight[examId];
    if (inFlight != null) return inFlight;

    final future = _fetchExamQuestionsFresh(examId);
    _examInFlight[examId] = future;
    try {
      final data = await future;
      _examCache[examId] = data;
      _examFetchedAt[examId] = DateTime.now();
      await _cacheService.write(_examCacheKey(userId, examId), data.toJson());
      return data;
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    } finally {
      _examInFlight.remove(examId);
    }
  }

  Future<ExamModel> _fetchExamQuestionsFresh(String examId) async {
    final examRows = await _api.getList(ApiConstants.exams);
    Map<String, dynamic>? examRaw;
    for (final item in examRows.whereType<Map<String, dynamic>>()) {
      if ((item['id'] ?? '').toString() == examId) {
        examRaw = item;
        break;
      }
    }
    final summary = examRaw != null
        ? _mapExamSummary(examRaw)
        : ExamModel(
            id: examId,
            title: 'Exam',
            subjectId: '',
            subjectName: 'Subject',
            durationMinutes: 60,
            questions: const [],
          );

    final rows = await _api.getList(ApiConstants.examQuestions(examId));
    final questions = <QuestionModel>[];
    for (final raw in rows.whereType<Map<String, dynamic>>()) {
      questions.add(_mapQuestion(raw));
    }

    return summary.copyWith(questions: questions);
  }

  @override
  Future<ExamResultModel> submitExam(
    String examId,
    Map<String, int> answers,
  ) async {
    throw UnimplementedError(
      'submitExam requires an active attempt id. Use startAttempt + submitAttempt flow.',
    );
  }

  @override
  Future<ExamAttemptModel> startAttempt(String examId, String studentId) async {
    final raw = await _api.post(ApiConstants.examAttempts(examId));
    return _mapAttempt(raw, examId: examId, studentId: studentId);
  }

  @override
  Future<ExamAttemptModel> submitAttempt(
    String attemptId,
    Map<String, String> answers,
  ) async {
    final payload = <String, String>{'answersJson': jsonEncode(answers)};
    final saved = await _api.post(
      ApiConstants.attemptAnswers(attemptId),
      data: payload,
    );
    final submitted = await _api.post(ApiConstants.attemptSubmit(attemptId));
    final merged = <String, dynamic>{...saved, ...submitted};
    _listFetchedAt = null;
    return _mapAttempt(merged);
  }

  ExamModel _mapExamSummary(Map<String, dynamic> raw) {
    final opensAt = DateTime.tryParse((raw['opensAt'] ?? '').toString());
    final closesAt = DateTime.tryParse((raw['closesAt'] ?? '').toString());
    final now = DateTime.now();
    final published = raw['published'] == true;

    ExamLifecycleState lifecycle;
    if (!published) {
      lifecycle = ExamLifecycleState.draft;
    } else if (opensAt != null &&
        closesAt != null &&
        now.isAfter(opensAt) &&
        now.isBefore(closesAt)) {
      lifecycle = ExamLifecycleState.active;
    } else if (closesAt != null && now.isAfter(closesAt)) {
      lifecycle = ExamLifecycleState.completed;
    } else {
      lifecycle = ExamLifecycleState.published;
    }

    final title = (raw['title'] ?? 'Exam').toString();
    final attempts = raw['attempts'];
    final attempt =
        attempts is List && attempts.isNotEmpty && attempts.first is Map
        ? attempts.first as Map
        : const <String, dynamic>{};
    final points = _asNullableDouble(attempt['score']);
    final maxPoints = _asNullableDouble(raw['maxPoints']) ?? 100;
    final score = points == null || maxPoints <= 0
        ? null
        : points / maxPoints * 100;
    final offering = raw['classOffering'] is Map
        ? raw['classOffering'] as Map
        : const <String, dynamic>{};
    final submitted =
        DateTime.tryParse((attempt['submittedAt'] ?? '').toString()) != null;
    final isCompleted = submitted || lifecycle == ExamLifecycleState.completed;

    return ExamModel(
      id: (raw['id'] ?? '').toString(),
      title: title,
      subjectId: (raw['classOfferingId'] ?? '').toString(),
      subjectName:
          (offering['subjectName'] ?? offering['displayName'] ?? 'Class')
              .toString(),
      durationMinutes: _asInt(raw['durationMinutes'], fallback: 60),
      scheduledAt: opensAt,
      lifecycleState: lifecycle,
      questions: const [],
      isCompleted: isCompleted,
      score: score,
      isTimeLimited: true,
    );
  }

  QuestionModel _mapQuestion(Map<String, dynamic> raw) {
    final optionsJson = (raw['optionsJson'] ?? '').toString();
    final type = _parseQuestionType((raw['type'] ?? 'mcq').toString());
    var options = _decodeOptions(optionsJson);
    if (options.isEmpty && type == QuestionType.trueFalse) {
      options = const ['True', 'False'];
    }

    return QuestionModel(
      id: (raw['questionId'] ?? raw['id'] ?? '').toString(),
      text: (raw['stem'] ?? '').toString(),
      type: type,
      options: options,
      correctIndex: -1,
      pointValue: _asDouble(raw['points'], fallback: 1),
    );
  }

  ExamAttemptModel _mapAttempt(
    Map<String, dynamic> raw, {
    String? examId,
    String? studentId,
  }) {
    final startedAt =
        DateTime.tryParse((raw['startedAt'] ?? '').toString()) ??
        DateTime.now();
    final submittedAt = DateTime.tryParse(
      (raw['submittedAt'] ?? '').toString(),
    );
    return ExamAttemptModel(
      id: (raw['id'] ?? '').toString(),
      examId: examId ?? (raw['examId'] ?? '').toString(),
      studentId: studentId ?? (raw['studentId'] ?? '').toString(),
      startedAt: startedAt,
      completedAt: submittedAt,
      answers: const {},
      score: _asNullableDouble(raw['score']),
      timeSpentSeconds: submittedAt == null
          ? 0
          : submittedAt.difference(startedAt).inSeconds,
    );
  }

  List<String> _decodeOptions(String raw) {
    if (raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {
      // no-op, fall through
    }
    return const [];
  }

  QuestionType _parseQuestionType(String raw) {
    switch (raw.toLowerCase()) {
      case 'true_false':
      case 'true-false':
      case 'truefalse':
        return QuestionType.trueFalse;
      case 'short_answer':
      case 'short-answer':
      case 'fillin':
      case 'fill-in':
      case 'fill_in':
      case 'long_answer':
      case 'essay':
        return QuestionType.shortAnswer;
      default:
        return QuestionType.multipleChoice;
    }
  }

  int _asInt(dynamic value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  double _asDouble(dynamic value, {required double fallback}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  double? _asNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  Future<String> _currentUserId() async {
    final user = await _storage.getUser();
    return (user?['id'] ?? '').toString();
  }

  String _listCacheKey(String userId) => userId.isEmpty
      ? 'student_exams_list_v1'
      : 'student_exams_list_v1_$userId';

  String _examCacheKey(String userId, String examId) {
    if (userId.isEmpty) return 'student_exam_v1_$examId';
    return 'student_exam_v1_${userId}_$examId';
  }

  void _restoreListCache(String userId) {
    if (_listCache != null) return;
    final entry = _cacheService.read(_listCacheKey(userId));
    if (entry == null || entry.data is! List) return;
    _listCache = (entry.data as List)
        .whereType<Map<String, dynamic>>()
        .map(ExamModel.fromJson)
        .toList();
    _listFetchedAt = entry.savedAt;
  }

  void _restoreExamCache(String userId, String examId) {
    if (_examCache.containsKey(examId)) return;
    final entry = _cacheService.read(_examCacheKey(userId, examId));
    if (entry == null || entry.data is! Map<String, dynamic>) return;
    _examCache[examId] = ExamModel.fromJson(
      Map<String, dynamic>.from(entry.data as Map),
    );
    _examFetchedAt[examId] = entry.savedAt;
  }

  @override
  List<ExamModel>? getCached() => _listCache;

  @override
  void clearCache() {
    _listCache = null;
    _listFetchedAt = null;
    _listInFlight = null;
    _examCache.clear();
    _examFetchedAt.clear();
    _examInFlight.clear();
  }
}
