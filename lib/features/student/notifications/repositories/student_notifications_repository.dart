import '../models/notification_model.dart';

abstract class StudentNotificationsRepository {
  /// Returns locally-cached notifications, or null on cold start.
  List<NotificationModel>? getCached();

  Future<List<NotificationModel>> fetchNotifications();
  Future<void> markAsRead(String id);
  Future<void> markAsUnread(String id);
  Future<void> markAllAsRead();
  void clearCache() {}
}
