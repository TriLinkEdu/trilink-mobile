import '../models/ai_assistant_models.dart';

abstract class StudentAiAssistantRepository {
  Future<AiAssistantData> fetchAssistantData();

  /// Send a tutor message and get the assistant's reply, including any RAG
  /// source citations the engine returned.
  Future<AiChatMessage> getAiReply(String message);

  /// Previously-exchanged tutor messages, oldest-first.
  Future<List<AiChatMessage>> getChatHistory({int limit});
}
