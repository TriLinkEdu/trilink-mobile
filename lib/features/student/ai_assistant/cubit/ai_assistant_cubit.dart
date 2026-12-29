import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/storage_service.dart';
import '../models/ai_assistant_models.dart';
import '../repositories/student_ai_assistant_repository.dart';
import 'ai_assistant_state.dart';

export 'ai_assistant_state.dart';

class AiAssistantCubit extends Cubit<AiAssistantState> {
  final StudentAiAssistantRepository _repository;
  final StorageService _storage;
  static const String _learningPathOverridesKey =
      'student_ai_learning_path_overrides';
  static const String _bookmarksKey = 'ai_learning_path_bookmarks';

  AiAssistantCubit(this._repository, this._storage)
    : super(const AiAssistantState());

  Future<void> loadAssistantData({bool suppressError = false}) async {
    emit(state.copyWith(status: AiAssistantStatus.loading));
    try {
      final data = await _repository.fetchAssistantData();
      final merged = await _withPersistedLearningPath(data);
      emit(AiAssistantState(status: AiAssistantStatus.loaded, data: merged));
    } catch (e) {
      if (suppressError) {
        emit(
          const AiAssistantState(
            status: AiAssistantStatus.loaded,
            data: AiAssistantData(
              learningPath: [],
              resources: [],
              insights: [],
            ),
          ),
        );
      } else {
        emit(
          state.copyWith(
            status: AiAssistantStatus.error,
            errorMessage: 'Unable to load AI assistant content right now: $e',
          ),
        );
      }
    }
  }

  /// Seeds state from route args (e.g. focused step) and merges local bookmarks.
  Future<void> seedAssistantData(AiAssistantData data) async {
    emit(state.copyWith(status: AiAssistantStatus.loading));
    final merged = await _withPersistedLearningPath(data);
    emit(AiAssistantState(status: AiAssistantStatus.loaded, data: merged));
  }

  Future<void> toggleLearningPathBookmark(LearningPathItemModel item) async {
    final current = state.data;
    if (current == null) return;

    final nextBookmarked = !item.isBookmarked;
    final bookmarkIds = _readBookmarkIds();
    if (nextBookmarked) {
      bookmarkIds.add(item.topicId);
    } else {
      bookmarkIds.remove(item.topicId);
    }
    await _storage.setString(
      _bookmarksKey,
      jsonEncode(bookmarkIds.toList()),
    );

    final updatedPath = current.learningPath
        .map(
          (it) => _sameLearningPathItem(it, item)
              ? it.copyWith(isBookmarked: nextBookmarked)
              : it,
        )
        .toList();

    emit(
      state.copyWith(
        data: AiAssistantData(
          learningPath: updatedPath,
          resources: current.resources,
          insights: current.insights,
        ),
      ),
    );
  }

  Future<void> markLearningPathComplete(LearningPathItemModel item) async {
    final current = state.data;
    if (current == null) return;

    final updatedPath = current.learningPath
        .map(
          (it) => _sameLearningPathItem(it, item)
              ? it.copyWith(isCompleted: true, currentMastery: 1.0)
              : it,
        )
        .toList();

    final updatedData = AiAssistantData(
      learningPath: updatedPath,
      resources: current.resources,
      insights: current.insights,
    );
    emit(state.copyWith(data: updatedData));
    await _saveLearningPathOverrides(updatedPath);
  }

  Future<AiAssistantData> _withPersistedLearningPath(
    AiAssistantData data,
  ) async {
    final overrides = _readLearningPathOverrides();
    final bookmarkIds = _readBookmarkIds();

    final mergedPath = data.learningPath.map((item) {
      final raw = overrides[_learningPathKey(item)];
      var merged = item.copyWith(
        isBookmarked: bookmarkIds.contains(item.topicId),
      );

      if (raw is Map<String, dynamic>) {
        final isCompleted = raw['isCompleted'];
        final currentMastery = raw['currentMastery'];
        merged = merged.copyWith(
          isCompleted: isCompleted is bool ? isCompleted : merged.isCompleted,
          currentMastery: currentMastery is num
              ? currentMastery.toDouble()
              : merged.currentMastery,
        );
      }

      return merged;
    }).toList();

    return AiAssistantData(
      learningPath: mergedPath,
      resources: data.resources,
      insights: data.insights,
    );
  }

  Set<String> _readBookmarkIds() {
    final raw = _storage.getString(_bookmarksKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>{};
      return decoded
          .map((e) => e.toString())
          .where((id) => id.isNotEmpty)
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Map<String, dynamic> _readLearningPathOverrides() {
    final raw = _storage.getString(_learningPathOverridesKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return const {};
    } catch (e) {
      return const {};
    }
  }

  Future<void> _saveLearningPathOverrides(
    List<LearningPathItemModel> items,
  ) async {
    final map = <String, dynamic>{
      for (final item in items)
        _learningPathKey(item): {
          'isCompleted': item.isCompleted,
          'currentMastery': item.currentMastery,
        },
    };
    await _storage.setString(_learningPathOverridesKey, jsonEncode(map));
  }

  String _learningPathKey(LearningPathItemModel item) {
    return '${item.topicId}|${item.topicName}'.toLowerCase();
  }

  bool _sameLearningPathItem(
    LearningPathItemModel left,
    LearningPathItemModel right,
  ) {
    return _learningPathKey(left) == _learningPathKey(right);
  }
}
