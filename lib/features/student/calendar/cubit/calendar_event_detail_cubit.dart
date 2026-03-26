import 'package:flutter_bloc/flutter_bloc.dart';
import '../repositories/student_calendar_repository.dart';
import 'calendar_event_detail_state.dart';

export 'calendar_event_detail_state.dart';

class CalendarEventDetailCubit extends Cubit<CalendarEventDetailState> {
  final StudentCalendarRepository _repository;
  final String eventId;
  DateTime? _lastLoadedAt;


  CalendarEventDetailCubit(this._repository, this.eventId)
    : super(const CalendarEventDetailState());

  Future<void> loadIfNeeded() async {
    // Skip if already loaded (state has data)
    if (state.status == CalendarEventDetailStatus.loaded && state.event != null) {
      return;
    }

    final cachedMonth = _repository.peekMonth(DateTime.now());
    if (cachedMonth != null) {
      final found = cachedMonth.where((e) => e.id == eventId).toList();
      final event = found.isNotEmpty ? found.first : null;
      if (event != null && state.status != CalendarEventDetailStatus.loaded) {
        emit(state.copyWith(
          status: CalendarEventDetailStatus.loaded,
          event: event,
          errorMessage: null,
        ));
      }
      _silentRefresh();
      return;
    }

    await loadEvent();
  }

  Future<void> _silentRefresh() async {
    try {
      final event = await _repository.fetchEventById(eventId);
      if (!isClosed) {
        emit(state.copyWith(
          status: CalendarEventDetailStatus.loaded,
          event: event,
          errorMessage: null,
        ));
        _lastLoadedAt = DateTime.now();
      }
    } catch (_) {}
  }

  Future<void> loadEvent() async {
    emit(state.copyWith(status: CalendarEventDetailStatus.loading));
    try {
      final event = await _repository.fetchEventById(eventId);
      emit(
        CalendarEventDetailState(
          status: CalendarEventDetailStatus.loaded,
          event: event,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: CalendarEventDetailStatus.error,
          errorMessage: e.toString(),
        ),
      );
    }
  }
}
