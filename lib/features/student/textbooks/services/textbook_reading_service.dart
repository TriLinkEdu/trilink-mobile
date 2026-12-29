import 'dart:convert';
import '../models/textbook_reading_models.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/services/storage_service.dart';

/// Service for managing textbook reading state
class TextbookReadingService {
  static const String _storageKey = 'textbook_reading_states';

  /// Save reading state to storage
  static Future<void> saveReadingState(
    String textbookId,
    TextbookReadingState state,
  ) async {
    try {
      final storage = sl<StorageService>();
      final key = '${_storageKey}_$textbookId';
      await storage.setString(key, jsonEncode(state.toJson()));
    } catch (e) {
      // Ignore storage errors
    }
  }

  /// Load reading state from storage
  static Future<TextbookReadingState?> loadReadingState(
    String textbookId,
  ) async {
    try {
      final storage = sl<StorageService>();
      final key = '${_storageKey}_$textbookId';
      final jsonString = storage.getString(key);
      if (jsonString != null && jsonString.isNotEmpty) {
        final json = jsonDecode(jsonString) as Map<String, dynamic>;
        return TextbookReadingState.fromJson(json);
      }
    } catch (e) {
      // Ignore storage errors
    }
    return null;
  }

  /// Update reading progress
  static Future<void> updateProgress(
    String textbookId,
    int currentPage,
    int totalPages, {
    Duration? additionalReadingTime,
  }) async {
    final existing = await loadReadingState(textbookId);
    final now = DateTime.now();

    final newState =
        (existing ??
                TextbookReadingState(textbookId: textbookId, lastReadAt: now))
            .copyWith(
              currentPage: currentPage,
              totalPages: totalPages,
              lastReadAt: now,
              totalReadingTime: existing != null
                  ? existing.totalReadingTime +
                        (additionalReadingTime ?? Duration.zero)
                  : (additionalReadingTime ?? Duration.zero),
            );

    await saveReadingState(textbookId, newState);
  }
}
