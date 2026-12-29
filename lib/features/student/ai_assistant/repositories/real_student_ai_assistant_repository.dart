import '../../../../core/network/api_client.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/local_cache_service.dart';
import '../models/ai_assistant_models.dart';
import 'student_ai_assistant_repository.dart';

class RealStudentAiAssistantRepository implements StudentAiAssistantRepository {
  final ApiClient _api;
  final String Function() _getStudentId;
  final LocalCacheService _cacheService;

  RealStudentAiAssistantRepository({
    ApiClient? apiClient,
    required String Function() getStudentId,
    required LocalCacheService cacheService,
  })  : _api = apiClient ?? ApiClient(),
        _getStudentId = getStudentId,
        _cacheService = cacheService;

  @override
  Future<AiAssistantData> fetchAssistantData() async {
    final cached = _restoreCache();
    try {
      // Fetch all three in parallel
      final results = await Future.wait([
        _fetchLearningPath(),
        _fetchRecommendations(),
        _fetchEvaluate(),
      ]);

      final data = AiAssistantData(
        learningPath: results[0] as List<LearningPathItemModel>,
        resources: results[1] as List<ResourceRecommendationModel>,
        insights: results[2] as List<EvaluateInsightModel>,
      );
      await _cacheService.write(_cacheKey, data.toJson());
      return data;
    } catch (e) {
      if (cached != null) return cached;
      return const AiAssistantData(
        learningPath: [],
        resources: [],
        insights: [],
      );
    }
  }

  @override
  Future<AiChatMessage> getAiResponse(String message) async {
    try {
      final response = await _api.post(
        ApiConstants.aiChat,
        data: {
          'student_id': _getStudentId(),
          'message': message,
          'grade_level': 9,
        },
      );

      // Safety guard: if the offline sync queue interceptor resolves with a
      // fake 202 instead of forwarding the real error, catch it here.
      if (response['status'] == 'queued_offline') {
        throw Exception('Network error: cannot reach the AI assistant right now.');
      }

      final answer = response['answer'] as String?;

      // Check if it's an error message
      if (answer != null && answer.contains('not configured')) {
        throw Exception('AI service is not available. Please contact support.');
      }

      return AiChatMessage(
        text: answer ?? 'Sorry, I could not generate a response.',
        isUser: false,
        timestamp: DateTime.now(),
      );
    } catch (e) {
      if (e.toString().contains('not configured')) {
        rethrow;
      }
      throw Exception('Failed to get AI response: ${e.toString()}');
    }
  }

  @override
  Future<List<AiChatMessage>> fetchChatHistory({int limit = 20}) async {
    final response = await _api.get(
      ApiConstants.aiChatHistory(_getStudentId()),
      queryParameters: {'limit': limit.toString()},
    );
    
    final messages = response['messages'] as List? ?? [];
    return messages.map((m) {
      final msg = m as Map<String, dynamic>;
      return AiChatMessage(
        text: msg['message'] as String,
        isUser: msg['role'] == 'user',
        timestamp: DateTime.parse(msg['timestamp'] as String),
      );
    }).toList();
  }

  Future<List<LearningPathItemModel>> _fetchLearningPath() async {
    try {
      final response = await _api.get(
        ApiConstants.aiLearningPath(_getStudentId()),
      );
      
      // Check if it's stub data
      if (response['source'] == 'stub') {
        return [];
      }
      
      final topics = response['topics'] as List? ?? [];
      return topics
          .map((t) => LearningPathItemModel.fromJson(t as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<ResourceRecommendationModel>> _fetchRecommendations() async {
    try {
      final response = await _api.get(
        ApiConstants.aiRecommendations(_getStudentId()),
        queryParameters: {'limit': '5'},
      );
      
      // Check if it's stub data
      if (response['source'] == 'stub') {
        return [];
      }
      
      final resources = response['resources'] as List? ?? [];
      return resources
          .map((r) => ResourceRecommendationModel.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<EvaluateInsightModel>> _fetchEvaluate() async {
    try {
      final response = await _api.get(
        ApiConstants.aiEvaluate(_getStudentId()),
      );
      
      // Convert backend response to insights
      final insights = <EvaluateInsightModel>[];
      
      if (response['attendance'] != null) {
        final att = response['attendance'] as Map<String, dynamic>;
        insights.add(EvaluateInsightModel(
          title: 'Attendance',
          summary: '${att['rate']}% attendance rate',
          recommendation: att['status'] == 'good' 
              ? 'Keep up the great attendance!' 
              : 'Try to attend more classes',
        ));
      }
      
      if (response['performance'] != null) {
        final perf = response['performance'] as Map<String, dynamic>;
        insights.add(EvaluateInsightModel(
          title: 'Performance',
          summary: '${perf['average_score']}% average score',
          recommendation: perf['trend'] == 'improving' 
              ? 'Great progress!' 
              : 'Focus on weak areas',
        ));
      }
      
      if (response['engagement'] != null) {
        final eng = response['engagement'] as Map<String, dynamic>;
        insights.add(EvaluateInsightModel(
          title: 'Engagement',
          summary: '${eng['streak']} day streak',
          recommendation: 'Keep logging in daily!',
        ));
      }
      
      return insights;
    } catch (e) {
      return [];
    }
  }

  Future<void> updateMastery({
    required String topicId,
    required bool isCorrect,
  }) async {
    await _api.post(
      ApiConstants.aiMasteryUpdate,
      data: {
        'student_id': _getStudentId(),
        'topic_id': topicId,
        'is_correct': isCorrect,
      },
    );
  }

  Future<Map<String, dynamic>> getMastery(String topicId) async {
    return await _api.get(
      ApiConstants.aiMastery(_getStudentId(), topicId),
    );
  }

  Future<List<Map<String, dynamic>>> getWeakTopics(String subjectId) async {
    final response = await _api.get(
      ApiConstants.aiWeakTopics(_getStudentId(), subjectId),
    );
    return (response['weak_topics'] as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getNextQuestion(String topicId) async {
    return await _api.get(
      ApiConstants.aiNextQuestion(_getStudentId(), topicId),
    );
  }

  Future<Map<String, dynamic>> getWeeklySummary() async {
    return await _api.get(
      ApiConstants.aiWeeklySummary(_getStudentId()),
    );
  }

  String get _cacheKey => 'student_ai_assistant_v1_${_getStudentId()}';

  AiAssistantData? _restoreCache() {
    final entry = _cacheService.read(_cacheKey);
    if (entry == null || entry.data is! Map<String, dynamic>) return null;
    return AiAssistantData.fromJson(
      Map<String, dynamic>.from(entry.data as Map),
    );
  }
}
