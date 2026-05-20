import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_attendance_repository.dart';
import 'attendance_state.dart';

export 'attendance_state.dart';

class AttendanceCubit extends Cubit<AttendanceState> {
  final StudentAttendanceRepository _repository;
  DateTime? _lastLoadedAt;

  AttendanceCubit(this._repository) : super(const AttendanceState());

  Future<void> loadIfNeeded([String? studentId]) async {
    // Skip if already loaded (state has data)
    if (state.status == AttendanceStatus.loaded && state.records.isNotEmpty) {
      return;
    }

    final cached = _repository.getCached();
    if (cached != null) {
      if (state.status != AttendanceStatus.loaded) {
        emit(state.copyWith(
          status: AttendanceStatus.loaded,
          records: cached,
          errorMessage: null,
        ));
      }
      unawaited(_silentRefresh());
      return;
    }

    await loadAttendance(studentId);
  }

  Future<void> loadAttendance([String? studentId]) async {
    emit(state.copyWith(status: AttendanceStatus.loading));
    try {
      final records = await _repository.fetchAttendanceRecords();
      emit(AttendanceState(status: AttendanceStatus.loaded, records: records));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(state.copyWith(
        status: AttendanceStatus.error,
        errorMessage: 'Unable to load attendance records.',
      ));
    }
  }

  Future<void> _silentRefresh([String? studentId]) async {
    try {
      final records = await _repository.fetchAttendanceRecords();
      if (!isClosed) {
        emit(AttendanceState(status: AttendanceStatus.loaded, records: records));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }
}
