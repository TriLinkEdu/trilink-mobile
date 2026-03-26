import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../repositories/student_analytics_repository.dart';
import 'performance_trends_state.dart';

class PerformanceTrendsCubit extends Cubit<PerformanceTrendsState> {
  final StudentAnalyticsRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  PerformanceTrendsCubit(this._repository)
    : super(const PerformanceTrendsState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == PerformanceTrendsStatus.loaded && state.trends != null) {
      return;
    }

    final cached = _repository.getCachedTrends();
    if (cached != null) {
      if (state.status != PerformanceTrendsStatus.loaded) {
        emit(state.copyWith(
          status: PerformanceTrendsStatus.loaded,
          trends: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadTrends();
  }

  Future<void> loadTrends() async {
    emit(state.copyWith(status: PerformanceTrendsStatus.loading));
    try {
      final trends = await _repository.fetchPerformanceTrends();
      emit(
        state.copyWith(
          status: PerformanceTrendsStatus.loaded,
          trends: trends,
          errorMessage: null,
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (_) {
      emit(
        state.copyWith(
          status: PerformanceTrendsStatus.error,
          errorMessage: 'Unable to load performance trends.',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final trends = await _repository.fetchPerformanceTrends();
      if (!isClosed) {
        emit(state.copyWith(
          status: PerformanceTrendsStatus.loaded,
          trends: trends,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
