import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/services/api_service.dart';
import '../../../../features/auth/services/auth_service.dart';
import '../repositories/student_dashboard_repository.dart';
import 'dashboard_state.dart';

export 'dashboard_state.dart';

class DashboardCubit extends Cubit<DashboardState> {
  final StudentDashboardRepository _repository;
  DateTime? _lastLoadedAt;

  static const Duration _ttl = Duration(minutes: 10);

  DashboardCubit(this._repository) : super(const DashboardState());

  Future<void> loadIfNeeded() async {
    // Cubit still alive and data is fresh — skip entirely.
    if (state.status == DashboardStatus.loaded &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < _ttl)
      return;

    // SWR: show cached data immediately, then background-refresh.
    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != DashboardStatus.loaded) {
        emit(DashboardState(status: DashboardStatus.loaded, data: cached));
      }
      unawaited(_silentRefresh());
      return;
    }

    // Truly cold — show skeleton and wait.
    await loadDashboard();
  }

  Future<void> loadDashboard() async {
    emit(state.copyWith(status: DashboardStatus.loading));
    try {
      final data = await _repository.fetchDashboardData();
      emit(DashboardState(status: DashboardStatus.loaded, data: data));
      _lastLoadedAt = DateTime.now();
      unawaited(_prefetchOfflineData());
    } catch (e) {
      emit(
        state.copyWith(
          status: DashboardStatus.error,
          errorMessage: e.toString(),
        ),
      );
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final data = await _repository.fetchDashboardData();
      if (!isClosed) {
        emit(DashboardState(status: DashboardStatus.loaded, data: data));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {} // keep showing cached data on network failure
  }

  Future<void> _prefetchOfflineData() async {
    try {
      final sid = AuthService().currentUser?.id;
      if (sid == null || sid.isEmpty) return;

      // Pre-cache attendance records
      final cachedAt = await AppDatabase.instance.attendanceCachedAt(sid);
      final stale =
          cachedAt == null || DateTime.now().difference(cachedAt).inHours >= 4;
      if (stale) {
        final today = DateTime.now();
        final dateStr =
            '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
        final data = await ApiService().getStudentAttendanceByDay(sid, dateStr);
        final records = (data['records'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map((r) => {...r, 'sessionDate': dateStr})
            .toList();
        await AppDatabase.instance.upsertAttendanceRecords(
          sid,
          'student',
          records,
        );
      }
    } catch (_) {}
  }
}
