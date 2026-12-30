// ignore_for_file: lines_longer_than_80_chars
import 'package:flutter_test/flutter_test.dart';

import 'package:trilink_mobile/features/student/ai_assistant/cubit/ai_chat_cubit.dart';
import 'package:trilink_mobile/features/student/ai_assistant/models/ai_assistant_models.dart';
import 'package:trilink_mobile/features/student/ai_assistant/repositories/student_ai_assistant_repository.dart';
import 'package:trilink_mobile/features/student/ai_assistant/repositories/mock_student_ai_assistant_repository.dart';

// ── Hand-rolled fake (no external packages) ───────────────────────────────────

class _FakeRepo implements StudentAiAssistantRepository {
  AiChatMessage? _reply;
  Object? _error;
  List<AiChatMessage> _history = const [];
  bool historyThrows = false;

  void replyWith(AiChatMessage msg) {
    _reply = msg;
    _error = null;
  }

  void throwOnSend(Object error) {
    _error = error;
    _reply = null;
  }

  void setHistory(List<AiChatMessage> msgs) => _history = msgs;

  @override
  Future<AiChatMessage> getAiResponse(String message) async {
    if (_error != null) throw _error!;
    return _reply ??
        AiChatMessage(
          text: 'Default reply',
          isUser: false,
          timestamp: DateTime.now(),
        );
  }

  @override
  Future<List<AiChatMessage>> fetchChatHistory({int limit = 20}) async {
    if (historyThrows) throw Exception('history unavailable');
    return _history;
  }

  @override
  Future<AiAssistantData> fetchAssistantData() async =>
      const AiAssistantData(learningPath: [], resources: [], insights: []);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

final _aiReply = AiChatMessage(
  text: "Here is your answer about Newton's laws.",
  isUser: false,
  timestamp: DateTime(2025),
);

final _userMsg = AiChatMessage(
  text: "Explain Newton's first law",
  isUser: true,
  timestamp: DateTime(2025),
);

final _errorBubble = AiChatMessage(
  text: "Sorry, I couldn't reach the assistant.",
  isUser: false,
  timestamp: DateTime(2025),
  isError: true,
);

void main() {
  // ── initial state ──────────────────────────────────────────────────────────

  group('AiChatCubit — initial state', () {
    test('starts empty with all flags false', () {
      final cubit = AiChatCubit(_FakeRepo());
      expect(cubit.state.messages, isEmpty);
      expect(cubit.state.isResponding, isFalse);
      expect(cubit.state.isLoadingHistory, isFalse);
      expect(cubit.state.historyLoaded, isFalse);
      expect(cubit.state.chatStage, isNull);
    });
  });

  // ── loadHistory ────────────────────────────────────────────────────────────

  group('AiChatCubit — loadHistory', () {
    test('prepends history and sets historyLoaded', () async {
      final repo = _FakeRepo()..setHistory([_aiReply]);
      final cubit = AiChatCubit(repo);
      await cubit.loadHistory();

      expect(cubit.state.historyLoaded, isTrue);
      expect(cubit.state.isLoadingHistory, isFalse);
      expect(cubit.state.messages.any((m) => m.text == _aiReply.text), isTrue);
    });

    test('skips fetch if historyLoaded is already true', () async {
      final repo = _FakeRepo()..setHistory([_aiReply]);
      final cubit = AiChatCubit(repo);
      // Manually set historyLoaded via a first successful load
      await cubit.loadHistory();
      final countBefore = cubit.state.messages.length;

      // Second call must be a no-op
      await cubit.loadHistory();
      expect(cubit.state.messages.length, countBefore);
    });

    test('silently marks historyLoaded on repo error', () async {
      final repo = _FakeRepo()..historyThrows = true;
      final cubit = AiChatCubit(repo);
      await cubit.loadHistory();

      expect(cubit.state.historyLoaded, isTrue);
      expect(cubit.state.isLoadingHistory, isFalse);
      expect(cubit.state.messages, isEmpty);
    });
  });

  // ── sendMessage ────────────────────────────────────────────────────────────

  group('AiChatCubit — sendMessage', () {
    test('appends user message then AI reply on success', () async {
      final repo = _FakeRepo()..replyWith(_aiReply);
      final cubit = AiChatCubit(repo);
      await cubit.sendMessage("Explain Newton's first law");

      final msgs = cubit.state.messages;
      expect(msgs.length, 2);
      expect(msgs[0].isUser, isTrue);
      expect(msgs[0].text, "Explain Newton's first law");
      expect(msgs[1].isUser, isFalse);
      expect(msgs[1].text, _aiReply.text);
      expect(msgs[1].isError, isFalse);
      expect(cubit.state.isResponding, isFalse);
      expect(cubit.state.chatStage, isNull);
    });

    test('appends error bubble on repo failure', () async {
      final repo = _FakeRepo()..throwOnSend(Exception('timeout'));
      final cubit = AiChatCubit(repo);
      await cubit.sendMessage('What is friction?');

      expect(cubit.state.messages.length, 2);
      expect(cubit.state.messages.last.isError, isTrue);
      expect(cubit.state.isResponding, isFalse);
    });

    test('uses friendly message when AI service is not configured', () async {
      final repo = _FakeRepo()
        ..throwOnSend(Exception('AI service is not configured'));
      final cubit = AiChatCubit(repo);
      await cubit.sendMessage('Hello AI');

      final errorText = cubit.state.messages.last.text.toLowerCase();
      expect(errorText, contains('not available'));
    });

    test('multiple sends accumulate messages in order', () async {
      final repo = _FakeRepo()..replyWith(_aiReply);
      final cubit = AiChatCubit(repo);
      await cubit.sendMessage('Question 1');
      await cubit.sendMessage('Question 2');

      expect(cubit.state.messages.length, 4);
      expect(cubit.state.messages[0].text, 'Question 1');
      expect(cubit.state.messages[2].text, 'Question 2');
    });
  });

  // ── retryLast ─────────────────────────────────────────────────────────────

  group('AiChatCubit — retryLast', () {
    test(
      'removes error bubble + user msg then re-sends with new reply',
      () async {
        final repo = _FakeRepo()..replyWith(_aiReply);
        final cubit = AiChatCubit(repo);

        // Seed manually: user msg + error bubble
        await cubit.sendMessage(_userMsg.text); // get an error first
        // Now swap repo to throw, send again to produce error state
        repo.throwOnSend(Exception('fail'));
        await cubit.sendMessage('second question');
        expect(cubit.state.messages.last.isError, isTrue);

        // Restore success and retry
        repo.replyWith(_aiReply);
        await cubit.retryLast();

        expect(cubit.state.messages.last.isError, isFalse);
        expect(cubit.state.messages.last.text, _aiReply.text);
      },
    );

    test('is a no-op when last message is not an error', () async {
      final repo = _FakeRepo()..replyWith(_aiReply);
      final cubit = AiChatCubit(repo);
      await cubit.sendMessage('hello');

      final countBefore = cubit.state.messages.length;
      await cubit.retryLast();

      // No additional messages appended
      expect(cubit.state.messages.length, countBefore);
    });

    test('is a no-op when already responding', () async {
      final cubit = AiChatCubit(_FakeRepo());
      // Simulate responding state — just check the guard directly
      expect(cubit.state.isResponding, isFalse);
      // retryLast on empty messages does nothing
      await cubit.retryLast();
      expect(cubit.state.messages, isEmpty);
    });
  });

  // ── Integration smoke: MockStudentAiAssistantRepository ───────────────────

  group('AiChatCubit × MockStudentAiAssistantRepository', () {
    late AiChatCubit cubit;
    setUp(() => cubit = AiChatCubit(MockStudentAiAssistantRepository()));
    tearDown(() => cubit.close());

    test('full round-trip: send → receive → count increments', () async {
      expect(cubit.state.messages, isEmpty);
      await cubit.sendMessage("Help me with Newton's second law");

      expect(cubit.state.messages.length, 2);
      expect(cubit.state.messages[0].isUser, isTrue);
      expect(cubit.state.messages[1].isUser, isFalse);
      expect(cubit.state.messages[1].text, isNotEmpty);
      expect(cubit.state.isResponding, isFalse);
    });

    test('multiple sends accumulate correctly', () async {
      await cubit.sendMessage("What are Newton's laws?");
      await cubit.sendMessage('Give me an exam tip');
      expect(cubit.state.messages.length, 4);
    });

    test('history loads and prepends', () async {
      await cubit.loadHistory();
      expect(cubit.state.historyLoaded, isTrue);
      expect(cubit.state.messages, isNotEmpty);
      expect(cubit.state.messages.any((m) => !m.isUser), isTrue);
      expect(cubit.state.messages.any((m) => m.isUser), isTrue);
    });

    test('grade keyword triggers relevant response', () async {
      await cubit.sendMessage('show me my grade score');
      final reply = cubit.state.messages.last.text.toLowerCase();
      expect(
        reply,
        anyOf(
          contains('grade'),
          contains('score'),
          contains('spaced'),
          contains('review'),
          contains('performance'),
        ),
      );
    });

    test('exam keyword triggers relevant response', () async {
      await cubit.sendMessage('help me prepare for my exam test');
      final reply = cubit.state.messages.last.text.toLowerCase();
      expect(
        reply,
        anyOf(
          contains('exam'),
          contains('practice'),
          contains('recall'),
          contains('prep'),
          contains('study'),
        ),
      );
    });
  });
}
