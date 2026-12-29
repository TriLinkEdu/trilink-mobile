import 'package:equatable/equatable.dart';
import '../models/chat_models.dart';

enum ConversationStatus { initial, loading, loaded, error }

class ChatConversationState extends Equatable {
  final ConversationStatus status;
  final List<ChatMessageModel> messages;
  final String? errorMessage;

  /// Whether older messages may still exist before the earliest one loaded.
  final bool hasMore;

  /// True while a "load older" page request is in flight.
  final bool isLoadingMore;

  /// Ids of other users currently typing in this conversation.
  final List<String> typingUserIds;

  const ChatConversationState({
    this.status = ConversationStatus.initial,
    this.messages = const [],
    this.errorMessage,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.typingUserIds = const [],
  });

  ChatConversationState copyWith({
    ConversationStatus? status,
    List<ChatMessageModel>? messages,
    String? errorMessage,
    bool? hasMore,
    bool? isLoadingMore,
    List<String>? typingUserIds,
  }) {
    return ChatConversationState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      errorMessage: errorMessage,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      typingUserIds: typingUserIds ?? this.typingUserIds,
    );
  }

  @override
  List<Object?> get props =>
      [status, messages, errorMessage, hasMore, isLoadingMore, typingUserIds];
}
