// ignore_for_file: lines_longer_than_80_chars
import 'package:flutter_test/flutter_test.dart';

import 'package:trilink_mobile/features/student/ai_assistant/cubit/ai_assistant_cubit.dart';
import 'package:trilink_mobile/features/student/ai_assistant/models/ai_assistant_models.dart';
import 'package:trilink_mobile/features/student/ai_assistant/repositories/student_ai_assistant_repository.dart';
import 'package:trilink_mobile/features/student/ai_assistant/repositories/mock_student_ai_assistant_repository.dart';
import 'package:trilink_mobile/core/services/storage_service.dart';

// ── Minimal hand-rolled mocks (no external packages required) ────────────────

class _FakeRepo implements StudentAiAssistantRepository {
  AiAssistantData? _response;
  Object? _error;
  AiChatMessage? _chatResponse;
  Object? _chatError;

  void respondWith(AiAssistantData data) {
    _response = data;
    _error = null;
  }

  void throwWith(Object error) {
    _error = error;
    _response = null;
  }

  void respondChat(AiChatMessage msg) => _chatResponse = msg;
  void throwChat(Object error) => _chatError = error;

  @override
  Future<AiAssistantData> fetchAssistantData() async {
    if (_error != null) throw _error!;
    return _response!;
  }

  @override
  Future<AiChatMessage> getAiResponse(String message) async {
    if (_chatError != null) throw _chatError!;
    return _chatResponse ??
        AiChatMessage(
          text: 'Default reply',
          isUser: false,
          timestamp: DateTime.now(),
        );
  }

  @override
  Future<List<AiChatMessage>> fetchChatHistory({int limit = 20}) async =>
      const [];
}

class _FakeStorage implements StorageService {
  final Map<String, String> _store = {};

  @override
  String? getString(String key) => _store[key];

  @override
  Future<void> setString(String key, String value) async => _store[key] = value;

  // All unused StorageService methods: delegate to error to catch misuse.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

// ── Stub data (mirrors MockStudentAiAssistantRepository exactly) ─────────────

const _stubLearningPath = [
  LearningPathItemModel(
    topicId: 'topic1',
    topicName: 'Forces & Motion',
    currentMastery: 0.6,
    targetMastery: 0.8,
    sequenceOrder: 1,
    isCompleted: false,
    explanation: 'Start here — build your foundation in forces.',
  ),
  LearningPathItemModel(
    topicId: 'topic2',
    topicName: "Newton's Laws",
    currentMastery: 0.0,
    targetMastery: 0.8,
    sequenceOrder: 2,
    isCompleted: false,
    explanation: 'Prerequisite: Forces & Motion.',
  ),
  LearningPathItemModel(
    topicId: 'topic3',
    topicName: 'Friction & Gravity',
    currentMastery: 0.0,
    targetMastery: 0.8,
    sequenceOrder: 3,
    isCompleted: false,
    explanation: 'Advanced topic — unlocked after Newton\'s Laws.',
  ),
];

const _stubResources = [
  ResourceRecommendationModel(
    type: 'video',
    title: 'Intro to Newtonian Mechanics',
    url: 'https://www.khanacademy.org/science/physics/forces-newtons-laws',
    difficulty: 'medium',
    description: '12 min video covering core mechanics concepts.',
  ),
  ResourceRecommendationModel(
    type: 'worksheet',
    title: 'Practice Set: Forces & Motion',
    url: 'https://example.com/resources/forces-motion-practice.pdf',
    difficulty: 'medium',
    description: '20 min worksheet with 15 graded problems.',
  ),
  ResourceRecommendationModel(
    type: 'article',
    title: 'Exam Tips: Kinematics',
    url: 'https://example.com/articles/kinematics-exam-tips',
    difficulty: 'easy',
    description: '8 min read — common exam mistakes and how to avoid them.',
  ),
];

const _stubInsights = [
  EvaluateInsightModel(
    title: 'Strength',
    summary: 'You consistently perform well in conceptual questions.',
    recommendation:
        'Keep using quick concept summaries before problem-solving.',
  ),
  EvaluateInsightModel(
    title: 'Focus Area',
    summary: 'Numerical questions with multiple steps reduce your speed.',
    recommendation: 'Practice 3 timed multi-step problems daily for a week.',
  ),
];

const _stubData = AiAssistantData(
  learningPath: _stubLearningPath,
  resources: _stubResources,
  insights: _stubInsights,
);

AiAssistantCubit _make(_FakeRepo repo) =>
    AiAssistantCubit(repo, _FakeStorage());

void main() {
  // ── AiAssistantCubit ───────────────────────────────────────────────────────

  group('AiAssistantCubit — loadAssistantData', () {
    test('initial state is correct', () {
      final cubit = AiAssistantCubit(_FakeRepo(), _FakeStorage());
      expect(cubit.state.status, AiAssistantStatus.initial);
      expect(cubit.state.data, isNull);
      expect(cubit.state.errorMessage, isNull);
    });

    test('transitions loading → loaded with full data on success', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);

      final states = <AiAssistantStatus>[];
      cubit.stream.listen((s) => states.add(s.status));

      await cubit.loadAssistantData();
      await pumpEventQueue();

      expect(states, [AiAssistantStatus.loading, AiAssistantStatus.loaded]);
      expect(cubit.state.data, isNotNull);
      expect(cubit.state.data!.learningPath.length, 3);
      expect(cubit.state.data!.resources.length, 3);
      expect(cubit.state.data!.insights.length, 2);
    });

    test('learning path items have correct derived properties', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);
      await cubit.loadAssistantData();
      await pumpEventQueue();

      final path = cubit.state.data!.learningPath;
      final first = path.first;

      expect(first.topicId, 'topic1');
      expect(first.title, 'Forces & Motion');
      expect(first.progress, closeTo(0.75, 0.01));
      expect(first.isActive, isTrue);
      expect(first.isCompleted, isFalse);
      expect(first.step, 1);
      expect(first.masterySummary, '60% mastery · target 80%');
      expect(first.duration, isNotEmpty);
      expect(first.subject, isNotEmpty);
    });

    test('resources have correct derived properties', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);
      await cubit.loadAssistantData();
      await pumpEventQueue();

      final resources = cubit.state.data!.resources;

      final video = resources.firstWhere((r) => r.type == 'video');
      expect(video.title, 'Intro to Newtonian Mechanics');
      expect(video.level, 'medium');
      expect(video.estimatedTime, '~10 min');
      expect(video.id, video.url);

      final article = resources.firstWhere((r) => r.type == 'article');
      expect(article.estimatedTime, '~5 min');

      final worksheet = resources.firstWhere((r) => r.type == 'worksheet');
      expect(worksheet.estimatedTime, '~15 min');
    });

    test('insights have correct fields', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);
      await cubit.loadAssistantData();
      await pumpEventQueue();

      final insights = cubit.state.data!.insights;
      expect(insights[0].title, 'Strength');
      expect(insights[0].summary, isNotEmpty);
      expect(insights[0].recommendation, isNotEmpty);
      expect(insights[1].title, 'Focus Area');
      expect(insights[1].summary, isNotEmpty);
      expect(insights[1].recommendation, isNotEmpty);
    });

    test('transitions loading → error on repository failure', () async {
      final repo = _FakeRepo()..throwWith(Exception('AI unavailable'));
      final cubit = _make(repo);

      final states = <AiAssistantStatus>[];
      cubit.stream.listen((s) => states.add(s.status));

      await cubit.loadAssistantData();
      await pumpEventQueue();

      expect(states, [AiAssistantStatus.loading, AiAssistantStatus.error]);
      expect(cubit.state.errorMessage, isNotNull);
    });

    test(
      'suppressError=true gives loaded with empty data on failure',
      () async {
        final repo = _FakeRepo()..throwWith(Exception('network error'));
        final cubit = _make(repo);
        await cubit.loadAssistantData(suppressError: true);

        expect(cubit.state.status, AiAssistantStatus.loaded);
        expect(cubit.state.data!.learningPath, isEmpty);
        expect(cubit.state.data!.resources, isEmpty);
        expect(cubit.state.data!.insights, isEmpty);
      },
    );
  });

  group('AiAssistantCubit — markLearningPathComplete', () {
    test('marks item complete and sets currentMastery to 1.0', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);
      await cubit.loadAssistantData();
      await pumpEventQueue();
      await cubit.markLearningPathComplete(_stubLearningPath.first);

      final path = cubit.state.data!.learningPath;
      final completed = path.firstWhere((it) => it.topicId == 'topic1');

      expect(completed.isCompleted, isTrue);
      expect(completed.currentMastery, 1.0);
      expect(completed.progress, 1.0);
      expect(
        path.firstWhere((it) => it.topicId == 'topic2').isCompleted,
        isFalse,
      );
      expect(
        path.firstWhere((it) => it.topicId == 'topic3').isCompleted,
        isFalse,
      );
    });

    test('persists override to storage on complete', () async {
      final storage = _FakeStorage();
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = AiAssistantCubit(repo, storage);
      await cubit.loadAssistantData();
      await pumpEventQueue();
      await cubit.markLearningPathComplete(_stubLearningPath.first);

      expect(storage._store, isNotEmpty);
    });

    test('is a no-op when data is null', () async {
      final cubit = AiAssistantCubit(_FakeRepo(), _FakeStorage());
      final statesBefore = cubit.state;
      await cubit.markLearningPathComplete(_stubLearningPath.first);
      expect(cubit.state, statesBefore);
    });

    test('all items can be marked complete sequentially', () async {
      final repo = _FakeRepo()..respondWith(_stubData);
      final cubit = _make(repo);
      await cubit.loadAssistantData();
      await pumpEventQueue();
      for (final item in _stubLearningPath) {
        await cubit.markLearningPathComplete(item);
      }

      final path = cubit.state.data!.learningPath;
      expect(path.every((it) => it.isCompleted), isTrue);
      expect(path.every((it) => it.currentMastery == 1.0), isTrue);
    });
  });

  // ── MockStudentAiAssistantRepository (integration smoke test) ─────────────

  group('MockStudentAiAssistantRepository — full data contract', () {
    late MockStudentAiAssistantRepository mockRepo;

    setUp(() => mockRepo = MockStudentAiAssistantRepository());

    test('fetchAssistantData returns all three sections with data', () async {
      final data = await mockRepo.fetchAssistantData();
      expect(data.learningPath, isNotEmpty);
      expect(data.resources, isNotEmpty);
      expect(data.insights, isNotEmpty);
    });

    test('learning path items are sequenced and well-formed', () async {
      final data = await mockRepo.fetchAssistantData();
      final path = data.learningPath;

      // Ordered by sequenceOrder
      for (var i = 1; i < path.length; i++) {
        expect(path[i].sequenceOrder, greaterThan(path[i - 1].sequenceOrder));
      }

      for (final item in path) {
        expect(item.topicId, isNotEmpty);
        expect(item.topicName, isNotEmpty);
        expect(item.currentMastery, inInclusiveRange(0.0, 1.0));
        expect(item.targetMastery, inInclusiveRange(0.0, 1.0));
        expect(item.progress, inInclusiveRange(0.0, 1.0));
        expect(item.masterySummary, contains('%'));
        expect(item.duration, startsWith('~'));
        expect(item.subject, isNotEmpty);
      }
    });

    test(
      'resources are well-formed with valid type and non-empty URL',
      () async {
        final data = await mockRepo.fetchAssistantData();
        const validTypes = {'video', 'worksheet', 'article'};

        for (final r in data.resources) {
          expect(r.title, isNotEmpty);
          expect(r.url, isNotEmpty);
          expect(r.type.toLowerCase(), isIn(validTypes));
          expect(r.difficulty, isNotEmpty);
          expect(r.estimatedTime, startsWith('~'));
          expect(r.level, r.difficulty);
          expect(r.id, r.url);
        }
      },
    );

    test('insights are well-formed with all required fields', () async {
      final data = await mockRepo.fetchAssistantData();

      for (final insight in data.insights) {
        expect(insight.title, isNotEmpty);
        expect(insight.summary, isNotEmpty);
        expect(insight.recommendation, isNotEmpty);
      }
    });

    test('getAiResponse returns a non-empty answer message', () async {
      final message = await mockRepo.getAiResponse(
        'What should I focus on for my exam?',
      );
      expect(message.isUser, isFalse);
      expect(message.text, isNotEmpty);
      expect(message.isError, isFalse);
    });

    test('getAiResponse varies based on message content', () async {
      final gradeResponse = await mockRepo.getAiResponse('show me my grades');
      final examResponse = await mockRepo.getAiResponse('help with my exam');
      final assignmentResponse = await mockRepo.getAiResponse(
        'I have an assignment due',
      );

      // Each topic should produce a contextually relevant response.
      expect(
        gradeResponse.text.toLowerCase(),
        anyOf(contains('grade'), contains('score'), contains('spaced')),
      );
      expect(
        examResponse.text.toLowerCase(),
        anyOf(contains('exam'), contains('practice'), contains('recall')),
      );
      expect(
        assignmentResponse.text.toLowerCase(),
        anyOf(contains('assignment'), contains('chunk'), contains('timer')),
      );
    });

    test('fetchChatHistory returns pre-seeded conversation', () async {
      final history = await mockRepo.fetchChatHistory();
      expect(history, isNotEmpty);
      expect(history.any((m) => !m.isUser), isTrue); // has AI messages
      expect(history.any((m) => m.isUser), isTrue); // has user messages
    });

    test('AiAssistantData serialises and deserialises correctly', () async {
      final data = await mockRepo.fetchAssistantData();
      final json = data.toJson();
      final restored = AiAssistantData.fromJson(json);

      expect(restored.learningPath.length, data.learningPath.length);
      expect(restored.resources.length, data.resources.length);
      expect(restored.insights.length, data.insights.length);

      expect(
        restored.learningPath.first.topicId,
        data.learningPath.first.topicId,
      );
      expect(restored.resources.first.url, data.resources.first.url);
      expect(restored.insights.first.title, data.insights.first.title);
    });
  });
}
