import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/network/chat_realtime_service.dart';
import '../models/chat_models.dart';
import '../repositories/student_chat_repository.dart';
import 'chat_state.dart';

export 'chat_state.dart';

class ChatCubit extends Cubit<ChatState> {
  final StudentChatRepository _repository;
  final ChatRealtimeService? _realtime;
  DateTime? _lastLoadedAt;

  static const Duration _ttl = Duration(seconds: 20);

  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<Map<String, dynamic>>? _convSub;
  Timer? _refreshDebounce;

  ChatCubit(this._repository, {ChatRealtimeService? realtime})
      : _realtime = realtime,
        super(const ChatState()) {
    if (_realtime != null) {
      _realtime.ensureConnected();
      // A new message or conversation change anywhere should refresh the list
      // (preview + unread counts). Debounced so a burst is one refetch.
      _msgSub = _realtime.onMessage.listen((_) => _scheduleRefresh());
      _convSub = _realtime.onConversationUpdate.listen((_) => _scheduleRefresh());
    }
  }

  void _scheduleRefresh() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 400), () {
      _lastLoadedAt = null; // bypass TTL — we know something changed
      loadConversations();
    });
  }

  Future<void> loadIfNeeded() async {
    if (state.status == ChatStatus.loaded &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < _ttl) {
      return;
    }
    await loadConversations();
  }

  Future<void> loadConversations() async {
    emit(state.copyWith(status: ChatStatus.loading));
    try {
      final conversations = await _repository.fetchConversations();
      emit(ChatState(status: ChatStatus.loaded, conversations: conversations));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: ChatStatus.error,
          errorMessage: 'Unable to load conversations.',
        ),
      );
    }
  }

  Future<ChatConversationModel?> createConversation({
    required String title,
    required List<String> participantIds,
    required bool isGroup,
  }) async {
    try {
      final conversation = await _repository.createConversation(
        title: title,
        participantIds: participantIds,
        isGroup: isGroup,
      );
      await loadConversations();
      return conversation;
    } catch (e) {
      emit(
        state.copyWith(
          status: ChatStatus.error,
          errorMessage: 'Unable to create conversation.',
        ),
      );
      return null;
    }
  }

  @override
  Future<void> close() {
    _msgSub?.cancel();
    _convSub?.cancel();
    _refreshDebounce?.cancel();
    return super.close();
  }
}
