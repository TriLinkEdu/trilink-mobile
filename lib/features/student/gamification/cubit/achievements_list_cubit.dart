import 'package:flutter_bloc/flutter_bloc.dart';

import '../repositories/student_gamification_repository.dart';
import 'achievements_list_state.dart';

export 'achievements_list_state.dart';

class AchievementsListCubit extends Cubit<AchievementsListState> {
  final StudentGamificationRepository _repository;
  DateTime? _lastLoadedAt;


  AchievementsListCubit(this._repository)
    : super(const AchievementsListState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == AchievementsListStatus.loaded && state.achievements.isNotEmpty) {
      return;
    }

    final cached = _repository.getCachedAchievements();
    if (cached != null) {
      if (state.status != AchievementsListStatus.loaded) {
        emit(state.copyWith(
          status: AchievementsListStatus.loaded,
          achievements: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadAchievements();
  }

  Future<void> loadAchievements() async {
    emit(state.copyWith(status: AchievementsListStatus.loading));
    try {
      final achievements = await _repository.fetchAchievements();
      emit(
        AchievementsListState(
          status: AchievementsListStatus.loaded,
          achievements: achievements,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: AchievementsListStatus.error,
          achievements: [],
          errorMessage: 'Unable to load achievements.',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final achievements = await _repository.fetchAchievements();
      if (!isClosed) {
        emit(state.copyWith(
          status: AchievementsListStatus.loaded,
          achievements: achievements,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
