import '../models/chat_models.dart';

/// One page of messages plus whether older messages remain before [messages].
class MessagePage {
  final List<ChatMessageModel> messages; // oldest-first
  final bool hasMore;
  const MessagePage({required this.messages, required this.hasMore});
}

abstract class StudentChatRepository {
  Future<List<ChatConversationModel>> fetchConversations();
  Future<List<ChatMessageModel>> fetchMessages(String conversationId);

  /// Fetch a page of messages older than [before] (a message id). When
  /// [before] is null, returns the most recent page. Used for infinite scroll.
  Future<MessagePage> fetchMessagePage(
    String conversationId, {
    String? before,
    int limit,
  });

  Future<ChatMessageModel> sendMessage(
    String conversationId,
    String content, {
    MessageType type = MessageType.text,
  });
  Future<ChatConversationModel> createConversation({
    required String title,
    required List<String> participantIds,
    required bool isGroup,
  });
  Future<List<MessageReadReceipt>> fetchReadReceipts(String messageId);
  Future<List<ChatContactModel>> searchUsers(String query);
}
