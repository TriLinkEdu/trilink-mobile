import 'package:equatable/equatable.dart';
import '../models/chat_models.dart';

enum ConversationStatus { initial, loading, loaded, error }

class ChatConversationState extends Equatable {
  final ConversationStatus status;
  final List<ChatMessageModel> messages;
  final List<ChatMemberModel> members;
  final bool membersLoading;
  final String? errorMessage;
  final bool hasReachedMax;
  final Set<String> typingUsers;  // User IDs currently typing
  final bool isSocketConnected;

  const ChatConversationState({
    this.status = ConversationStatus.initial,
    this.messages = const [],
    this.members = const [],
    this.membersLoading = false,
    this.errorMessage,
    this.hasReachedMax = false,
    this.typingUsers = const {},
    this.isSocketConnected = false,
  });

  ChatConversationState copyWith({
    ConversationStatus? status,
    List<ChatMessageModel>? messages,
    List<ChatMemberModel>? members,
    bool? membersLoading,
    String? errorMessage,
    bool? hasReachedMax,
    Set<String>? typingUsers,
    bool? isSocketConnected,
  }) {
    return ChatConversationState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      members: members ?? this.members,
      membersLoading: membersLoading ?? this.membersLoading,
      errorMessage: errorMessage,
      hasReachedMax: hasReachedMax ?? this.hasReachedMax,
      typingUsers: typingUsers ?? this.typingUsers,
      isSocketConnected: isSocketConnected ?? this.isSocketConnected,
    );
  }

  @override
  List<Object?> get props => [status, messages, members, membersLoading, errorMessage, hasReachedMax, typingUsers, isSocketConnected];
}
