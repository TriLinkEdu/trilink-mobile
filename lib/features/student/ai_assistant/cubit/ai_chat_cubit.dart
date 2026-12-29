import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/ai_assistant_models.dart';
import '../repositories/student_ai_assistant_repository.dart';

part 'ai_chat_state.dart';

class AiChatCubit extends Cubit<AiChatState> {
  final StudentAiAssistantRepository _repository;

  AiChatCubit(this._repository) : super(const AiChatState());

  /// Load prior tutor messages so the transcript survives leaving the tab.
  /// Best-effort: a failure just leaves the conversation empty.
  Future<void> loadHistory() async {
    if (state.messages.isNotEmpty) return;
    try {
      final history = await _repository.getChatHistory(limit: 20);
      if (history.isEmpty || state.messages.isNotEmpty) return;
      emit(state.copyWith(messages: history));
    } catch (_) {
      // Start with an empty conversation.
    }
  }

  Future<void> sendMessage(String text) async {
    final userMessage = AiChatMessage(
      text: text,
      isUser: true,
      timestamp: DateTime.now(),
    );

    emit(
      state.copyWith(
        messages: [...state.messages, userMessage],
        isResponding: true,
      ),
    );

    try {
      final aiMessage = await _repository.getAiReply(text);
      emit(
        state.copyWith(
          messages: [...state.messages, aiMessage],
          isResponding: false,
        ),
      );
    } catch (_) {
      // Never surface raw exception strings to students.
      final errorMessage = AiChatMessage(
        text: "Sorry, I couldn't process that. Please try again.",
        isUser: false,
        timestamp: DateTime.now(),
      );

      emit(
        state.copyWith(
          messages: [...state.messages, errorMessage],
          isResponding: false,
        ),
      );
    }
  }
}
