import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../repositories/student_analytics_repository.dart';
import 'attendance_insights_state.dart';

class AttendanceInsightsCubit extends Cubit<AttendanceInsightsState> {
  final StudentAnalyticsRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  AttendanceInsightsCubit(this._repository)
    : super(const AttendanceInsightsState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == AttendanceInsightsStatus.loaded && state.insight != null) {
      return;
    }

    final cached = _repository.getCachedInsight();
    if (cached != null) {
      if (state.status != AttendanceInsightsStatus.loaded) {
        emit(state.copyWith(
          status: AttendanceInsightsStatus.loaded,
          insight: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadInsights();
  }

  Future<void> loadInsights() async {
    emit(state.copyWith(status: AttendanceInsightsStatus.loading));
    try {
      final insight = await _repository.fetchAttendanceInsight();
      emit(
        state.copyWith(
          status: AttendanceInsightsStatus.loaded,
          insight: insight,
          errorMessage: null,
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (_) {
      emit(
        state.copyWith(
          status: AttendanceInsightsStatus.error,
          errorMessage: 'Unable to load attendance insights.',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final insight = await _repository.fetchAttendanceInsight();
      if (!isClosed) {
        emit(state.copyWith(
          status: AttendanceInsightsStatus.loaded,
          insight: insight,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
