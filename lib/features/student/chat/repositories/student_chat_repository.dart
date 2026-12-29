import '../models/chat_models.dart';

abstract class StudentChatRepository {
  Future<List<ChatConversationModel>> fetchConversations();
  Future<List<ChatMessageModel>> fetchMessages(String conversationId, {int offset = 0, int limit = 50});
  Future<ChatMessageModel> sendMessage(String conversationId, String content, {String? replyToId});
  Future<ChatMessageModel> sendImageMessage(String conversationId, String imagePath);
  Future<ChatMessageModel> sendFileMessage(String conversationId, String filePath);
  Future<ChatMessageModel> editMessage(String conversationId, String messageId, String newContent);
  Future<void> deleteMessage(String conversationId, String messageId);
  Future<void> toggleReaction(String conversationId, String messageId, String emoji);
  Future<ChatConversationModel> createConversation({
    required String title,
    required List<String> participantIds,
    required bool isGroup,
  });
  Future<List<ChatMemberModel>> fetchConversationMembers(String conversationId);
  Future<ChatInteractionProfile> fetchInteractionProfile(String userId);
  Future<List<ChatContactModel>> searchUsers(String query);
  
  // Connection management
  Future<ConnectionModel> requestConnection(String recipientId);
  Future<ConnectionModel> acceptConnection(String connectionId);
  Future<ConnectionModel> rejectConnection(String connectionId);
  Future<void> cancelConnection(String connectionId);
  Future<Map<String, List<ConnectionModel>>> fetchConnections();
  
  // Blocking
  Future<BlockedUserModel> blockUser(String blockedId);
  Future<void> unblockUser(String blockedId);
  Future<List<BlockedUserModel>> fetchBlockedUsers();
  
  List<ChatConversationModel>? getCachedConversations() => null;
  List<ChatMessageModel>? getCachedMessages(String conversationId) => null;
  void appendMessageToCache(String conversationId, ChatMessageModel message) {}
  void updateMessageInCache(String conversationId, ChatMessageModel message) {}
  void patchConversationInCache(
    String conversationId, {
    String? lastText,
    DateTime? lastAt,
    int? unreadCount,
  }) {}
  void clearCache() {}
}
