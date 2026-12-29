import '../models/calendar_event_model.dart';

abstract class StudentCalendarRepository {
  /// Returns any in-memory cached events for [month] without a network call.
  /// Returns null if nothing is cached yet (cold start).
  List<CalendarEventModel>? peekMonth(DateTime month);

  Future<List<CalendarEventModel>> fetchEvents({DateTime? month});
  Future<CalendarEventModel> fetchEventById(String id);
  void clearCache() {}
}
