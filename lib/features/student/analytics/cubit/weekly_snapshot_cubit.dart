import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../repositories/student_analytics_repository.dart';
import 'weekly_snapshot_state.dart';

class WeeklySnapshotCubit extends Cubit<WeeklySnapshotState> {
  final StudentAnalyticsRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  WeeklySnapshotCubit(this._repository) : super(const WeeklySnapshotState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == WeeklySnapshotStatus.loaded && state.snapshot != null) {
      return;
    }

    final cached = _repository.getCachedSnapshot();
    if (cached != null) {
      if (state.status != WeeklySnapshotStatus.loaded) {
        emit(state.copyWith(
          status: WeeklySnapshotStatus.loaded,
          snapshot: cached,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadSnapshot();
  }

  Future<void> loadSnapshot() async {
    emit(state.copyWith(status: WeeklySnapshotStatus.loading));
    try {
      final snapshot = await _repository.fetchWeeklySnapshot();
      emit(
        state.copyWith(
          status: WeeklySnapshotStatus.loaded,
          snapshot: snapshot,
          errorMessage: null,
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: WeeklySnapshotStatus.error,
          errorMessage: 'Unable to load weekly snapshot.',
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final snapshot = await _repository.fetchWeeklySnapshot();
      if (!isClosed) {
        emit(state.copyWith(
          status: WeeklySnapshotStatus.loaded,
          snapshot: snapshot,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
