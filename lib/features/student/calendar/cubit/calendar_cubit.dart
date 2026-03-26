import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_calendar_repository.dart';
import 'calendar_state.dart';

export 'calendar_state.dart';

class CalendarCubit extends Cubit<CalendarState> {
  final StudentCalendarRepository _repository;
  DateTime? _lastLoadedAt;

  // No TTL - rely on cache-first loading with background refresh

  CalendarCubit(this._repository) : super(CalendarState());

  Future<void> loadIfNeeded({DateTime? month}) async {
    final target = month ?? state.selectedMonth;
    // Skip if already loaded for this month
    if (state.status == CalendarStatus.loaded &&
        state.selectedMonth.year == target.year &&
        state.selectedMonth.month == target.month &&
        state.events.isNotEmpty) {
      return;
    }

    final cached = _repository.peekMonth(target);
    if (cached != null) {
      if (state.status != CalendarStatus.loaded ||
          target.year != state.selectedMonth.year ||
          target.month != state.selectedMonth.month) {
        emit(state.copyWith(
          status: CalendarStatus.loaded,
          events: cached,
          selectedMonth: target,
        ));
      }
      unawaited(_silentRefresh(target));
      return;
    }

    await loadEvents(month: target);
  }

  Future<void> loadEvents({DateTime? month}) async {
    final target = month ?? state.selectedMonth;
    emit(state.copyWith(status: CalendarStatus.loading, selectedMonth: target));
    try {
      final events = await _repository.fetchEvents(month: target);
      emit(state.copyWith(status: CalendarStatus.loaded, events: events));
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(
          status: CalendarStatus.error,
          errorMessage: 'Unable to load calendar events: $e',
        ),
      );
    }
  }

  Future<void> _silentRefresh(DateTime month) async {
    try {
      final events = await _repository.fetchEvents(month: month);
      if (!isClosed) {
        emit(state.copyWith(status: CalendarStatus.loaded, events: events));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }

  void changeMonth(DateTime month) {
    loadEvents(month: month);
  }

  void previousMonth() {
    final m = state.selectedMonth;
    changeMonth(DateTime(m.year, m.month - 1));
  }

  void nextMonth() {
    final m = state.selectedMonth;
    changeMonth(DateTime(m.year, m.month + 1));
  }
}
